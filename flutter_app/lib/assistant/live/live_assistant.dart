import 'dart:async';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import '../assistant_intent.dart';
import '../assistant_service.dart';
import '../rules_parser.dart';
import 'live_audio.dart';

/// Live model; override with --dart-define=PMA_LIVE_MODEL=... when Google
/// renames it.
const pmaLiveModel = String.fromEnvironment(
  'PMA_LIVE_MODEL',
  defaultValue: 'gemini-2.5-flash-native-audio-preview-09-2025',
);

/// One line in the live transcript.
class LiveLine {
  LiveLine(this.text, {required this.fromUser});
  String text;
  final bool fromUser;
  bool finished = false;
}

enum LiveState { idle, connecting, listening, speaking, error }

/// Gemini Live (Firebase AI Logic) as a voice front end for PMA.
///
/// Gemini hears the operator (Urdu, Roman Urdu or English), talks back in a
/// natural voice and can be interrupted mid-sentence. It never touches data
/// itself: every request is passed to the `pma` tool, which is the same
/// [AssistantService] the text assistant uses. So validation, the
/// green/yellow/red limits, the read-back and the "haan before saving" rule
/// are unchanged, and the model can only say "saved" when the tool says so.
class LiveAssistant extends ChangeNotifier {
  LiveAssistant({
    required this.service,
    this.onNavigate,
    this.onReply,
    LiveAudio? audio,
  }) : _audio = audio ?? LiveAudio();

  final AssistantService service;

  /// Called when the assistant opens a screen (the session ends first).
  final void Function(NavTarget target)? onNavigate;

  /// Each tool reply, so the screen can show its status chips.
  final void Function(AssistantReply reply)? onReply;

  final LiveAudio _audio;
  LiveSession? _session;
  StreamSubscription<LiveServerResponse>? _sub;

  /// Bumped on every start/stop; async work from an older session checks it
  /// and backs out, so a late connect or timer cannot revive a stopped one.
  int _generation = 0;
  bool _disposed = false;
  Timer? _navTimer;

  /// Counts the operator's spoken turns. A question the app asked (pending)
  /// may only be answered after the operator has spoken again, so the model
  /// cannot ask and answer "haan" for them in one turn.
  int _operatorTurns = 0;
  int _lastHandledOperatorTurn = 0;
  ({int turn, String text})? _finalOperatorInput;
  Completer<void>? _operatorInputFinalized;
  bool _waitForQuestionTurnEnd = false;
  bool _toolBusy = false;

  LiveState state = LiveState.idle;
  String? error;
  final lines = <LiveLine>[];
  LiveLine? _userLine;
  LiveLine? _modelLine;

  bool get active => state != LiveState.idle && state != LiveState.error;

  static const _instructions = '''
You are PMA, the voice assistant of a snack factory's Packing & Monitoring App.
You talk with floor operators and supervisors who speak Urdu, Roman Urdu or
English. Always answer in the language they used; when they speak Urdu, reply
in natural, simple spoken Urdu. Keep every reply to one or two short sentences.

You do not know the factory's data yourself. For EVERY request about readings,
packing checks, entries, counts, missed entries, reports, settings, opening a
screen, fast mode, batch mode, undo, or any answer to a question the app asked
(including confirmations, corrections and requested details), call the tool
"pma" with the operator's request as a short command in English or Roman Urdu,
keeping every number exactly as said. Examples:
"peri peri humidity 45", "chips machine 3 masala weight 50 51 49 50 leakage
theek printing theek", "how many entries today", "aaj koi entry miss to nahi
hui", "aaj ki report", "open automations", "haan", "nahi 48 karo", "undo".

Then tell the operator what the tool replied, in their language, without
adding facts. Never say something was saved unless the tool result has
saved=true. If the tool asks a question (pending=true), ask it and wait. Do not
invent numbers, products or machines. Small talk and greetings need no tool.''';

  Future<void> start() async {
    if (active || _disposed) return;
    final gen = ++_generation;
    bool stale() => _disposed || gen != _generation;
    _set(LiveState.connecting);
    error = null;
    try {
      final allowed = await _audio.hasMicPermission();
      if (stale()) return;
      if (!allowed) {
        throw StateError('Microphone permission is needed for live voice.');
      }
      final model = FirebaseAI.googleAI().liveGenerativeModel(
        model: pmaLiveModel,
        systemInstruction: Content.system(_instructions),
        liveGenerationConfig: LiveGenerationConfig(
          responseModalities: [ResponseModalities.audio],
          speechConfig: SpeechConfig(voiceName: 'Kore'),
          inputAudioTranscription: AudioTranscriptionConfig(),
          outputAudioTranscription: AudioTranscriptionConfig(),
        ),
        tools: [
          Tool.functionDeclarations([
            FunctionDeclaration(
              'pma',
              'Runs one operator request in the PMA app and returns its reply. '
                  'Use it for all factory data, entries, reports, navigation and answers to app questions.',
              parameters: {
                'command': Schema.string(
                  description:
                      'The request as a short English or Roman Urdu command, numbers exactly as said.',
                ),
              },
            ),
          ]),
        ],
      );
      final session = await model.connect().timeout(
        const Duration(seconds: 15),
      );
      if (stale()) {
        // Stopped while connecting: close the late connection, do not use it.
        unawaited(session.close().catchError((_) {}));
        return;
      }
      _session = session;
      _operatorTurns = 0;
      _lastHandledOperatorTurn = 0;
      _finalOperatorInput = null;
      _waitForQuestionTurnEnd = false;
      _toolBusy = false;
      _sub = session.receive().listen(
        (r) => _onMessage(
          r,
        ).catchError((Object e) => _failIf(gen, 'Live voice stopped: $e')),
        onError: (Object e) => _failIf(gen, 'Live connection error: $e'),
        onDone: () {
          if (gen == _generation && active) {
            _fail('The live connection closed.');
          }
        },
      );
      await _audio.startMic(
        (chunk) => _session?.sendAudioRealtime(
          InlineDataPart(LiveAudio.inputMime, chunk),
        ),
        onError: (e) => _failIf(gen, 'Microphone stopped: $e'),
      );
      if (stale()) {
        await _teardown();
        return;
      }
      _set(LiveState.listening);
    } catch (e) {
      if (stale()) return;
      await _teardown();
      _fail(e is StateError ? e.message : 'Could not start live voice: $e');
    }
  }

  Future<void> stop() async {
    _generation++;
    await _teardown();
    if (!_disposed) _set(LiveState.idle);
  }

  void _failIf(int gen, String message) {
    if (gen == _generation && !_disposed) _fail(message);
  }

  Future<void> _teardown() async {
    _navTimer?.cancel();
    _navTimer = null;
    _signalFinalOperatorInput();
    final session = _session;
    _session = null;
    await _sub?.cancel();
    _sub = null;
    await _audio.dispose();
    if (session != null) {
      try {
        await session.close();
      } catch (_) {}
    }
    _userLine = null;
    _modelLine = null;
  }

  void _fail(String message) {
    debugPrint('PMA live: $message');
    _generation++;
    error = message;
    unawaited(_teardown());
    _set(LiveState.error);
  }

  void _set(LiveState s) {
    if (_disposed) return;
    state = s;
    notifyListeners();
  }

  Future<void> _onMessage(LiveServerResponse response) async {
    final m = response.message;
    if (m is LiveServerContent) {
      final input = m.inputTranscription;
      if ((input?.text ?? '').trim().isNotEmpty &&
          (_userLine?.text.trim().isEmpty ?? true)) {
        _operatorTurns++;
      }
      _userLine = _append(_userLine, input, fromUser: true);
      if (input?.finished == true) {
        final text = _userLine?.text.trim();
        if (text != null && text.isNotEmpty) {
          _finalOperatorInput = (turn: _operatorTurns, text: text);
          _signalFinalOperatorInput();
        }
        _userLine = null;
      }
      if (m.turnComplete == true) {
        if (_waitForQuestionTurnEnd) {
          // An unfinished request may still be transcribed while the model
          // asks the question. Do not reuse that request as its answer.
          _lastHandledOperatorTurn = _operatorTurns;
          _waitForQuestionTurnEnd = false;
        }
        _userLine?.finished = true;
        _userLine = null;
      }
      if (m.interrupted == true) {
        // The operator spoke over the model: drop the rest of its sentence.
        await _audio.stopPlayback();
        _modelLine?.finished = true;
        _modelLine = null;
        _set(LiveState.listening);
      }
      for (final part in m.modelTurn?.parts ?? const <Part>[]) {
        if (part is InlineDataPart && part.mimeType.startsWith('audio')) {
          if (state != LiveState.speaking) _set(LiveState.speaking);
          await _audio.play(part.bytes);
        }
      }
      _modelLine = _append(_modelLine, m.outputTranscription, fromUser: false);
      if (m.outputTranscription?.finished == true) _modelLine = null;
      if (m.turnComplete == true) {
        _modelLine?.finished = true;
        _modelLine = null;
        _set(LiveState.listening);
      }
    } else if (m is LiveServerToolCall) {
      await _onToolCall(m);
    } else if (m is GoingAwayNotice) {
      // Sessions are time-limited; the operator can tap to start again.
      _fail('The live session timed out. Tap to talk again.');
    }
  }

  LiveLine? _append(
    LiveLine? line,
    Transcription? t, {
    required bool fromUser,
  }) {
    final text = t?.text;
    if ((text == null || text.isEmpty) && t?.finished != true) return line;
    var l = line;
    if (text != null && text.isNotEmpty) {
      if (l == null) {
        l = LiveLine(text, fromUser: fromUser);
        lines.add(l);
      } else {
        l.text += text;
      }
    }
    if (l == null) return null;
    if (t?.finished == true) l.finished = true;
    if (!_disposed) notifyListeners();
    return l;
  }

  void _signalFinalOperatorInput() {
    final waiter = _operatorInputFinalized;
    _operatorInputFinalized = null;
    waiter?.complete();
  }

  ({int turn, String text})? get _freshOperatorInput {
    final input = _finalOperatorInput;
    if (_waitForQuestionTurnEnd ||
        input == null ||
        input.turn != _operatorTurns ||
        input.turn <= _lastHandledOperatorTurn) {
      return null;
    }
    return input;
  }

  Future<({int turn, String text})?> _waitForFinalOperatorInput() async {
    if (_waitForQuestionTurnEnd) return null;
    final expectedTurn = _operatorTurns > _lastHandledOperatorTurn
        ? _operatorTurns
        : _operatorTurns + 1;
    final waiter = Completer<void>();
    _operatorInputFinalized = waiter;
    try {
      await waiter.future.timeout(const Duration(milliseconds: 1500));
    } on TimeoutException {
      return null;
    } finally {
      if (identical(_operatorInputFinalized, waiter)) {
        _operatorInputFinalized = null;
      }
    }
    final input = _freshOperatorInput;
    return input?.turn == expectedTurn ? input : null;
  }

  Future<void> _onToolCall(LiveServerToolCall call) async {
    final gen = _generation;
    final responses = <FunctionResponse>[];
    NavTarget? navigate;
    for (final fc in call.functionCalls ?? const <FunctionCall>[]) {
      if (fc.name != 'pma') {
        responses.add(
          FunctionResponse(fc.name, {'error': 'unknown tool'}, id: fc.id),
        );
        continue;
      }
      var command = '${fc.args['command'] ?? ''}'.trim();
      final pending = service.pending;
      if (_toolBusy) {
        responses.add(
          FunctionResponse(fc.name, {
            'error': 'Wait for the current request to finish.',
            'pending': pending != null,
          }, id: fc.id),
        );
        continue;
      }
      var input = _freshOperatorInput;
      AssistantReply reply;
      _toolBusy = true;
      try {
        if (pending != null) {
          input ??= await _waitForFinalOperatorInput();
          if (gen != _generation) return;
          if (!identical(pending, service.pending)) {
            responses.add(
              FunctionResponse(fc.name, {
                'error': 'The pending action changed.',
                'pending': service.pending != null,
              }, id: fc.id),
            );
            continue;
          }
          if (input != null) {
            // Use the operator's words and consume the finalized turn once.
            _lastHandledOperatorTurn = input.turn;
            command = input.text;
          }
          final collectingDetails =
              pending.kind == PendingKind.needSection ||
              pending.kind == PendingKind.packingNeedInfo ||
              pending.kind == PendingKind.packingReview;
          if (input == null ||
              (!collectingDetails &&
                  service.rules.confirmReply(command).kind ==
                      ConfirmKind.unclear)) {
            responses.add(
              FunctionResponse(fc.name, {
                'error': 'The operator must say yes or tap Save to confirm.',
                'pending': true,
              }, id: fc.id),
            );
            continue;
          }
        }
        try {
          reply = await service.handle(command);
        } catch (e) {
          if (pending == null) rethrow;
          debugPrint('PMA live: pending action failed: $e');
          reply = AssistantReply(
            en: 'The action failed. Please check the app and try again.',
            ur: 'کارروائی ناکام رہی۔ ایپ چیک کریں اور دوبارہ کوشش کریں۔',
            source: AnswerSource.rules,
            pending: service.pending,
          );
        }
      } finally {
        if (gen == _generation) _toolBusy = false;
      }
      if (gen != _generation) return;
      _lastHandledOperatorTurn = _operatorTurns;
      _waitForQuestionTurnEnd = service.pending != null && input == null;
      onReply?.call(reply);
      navigate ??= reply.navigate;
      responses.add(
        FunctionResponse(fc.name, {
          'reply_english': reply.en,
          'reply_urdu': reply.ur,
          'saved': reply.saved,
          'pending': service.pending != null,
          if (reply.statuses.isNotEmpty) 'statuses': reply.statuses,
        }, id: fc.id),
      );
    }
    await _session?.sendToolResponse(responses);
    if (navigate != null) {
      // Let the model say where it is going, then leave this screen.
      final target = navigate;
      final gen = _generation;
      _navTimer?.cancel();
      _navTimer = Timer(const Duration(seconds: 3), () async {
        if (gen != _generation || _disposed) return;
        await stop();
        onNavigate?.call(target);
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_teardown());
    super.dispose();
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../assistant/app_assistant_store.dart';
import '../../assistant/assistant_intent.dart';
import '../../assistant/assistant_service.dart';
import '../../assistant/hybrid_ai.dart';
import '../../assistant/voice_io.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/sections.dart';
import '../../assistant/live/live_assistant.dart';
import '../../ui/dabba_mascot.dart';
import '../../providers/auth_provider.dart';
import '../../providers/entries_provider.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/firestore_service.dart';
import '../../services/local_storage_service.dart';
import '../../services/th_threshold_service.dart';
import '../../ui/dabba_guide.dart';
import '../../ui/pma_ui.dart';
import '../analytics/advanced_analytics_screen.dart';
import '../sections/section_home_screen.dart';
import '../sections/temp_humidity/temp_humidity_screen.dart';
import '../automations/automations_screen.dart';
import '../extraction/extraction_screen.dart';
import '../settings/settings_screen.dart';
import '../../assistant/hybrid_ai_factory.dart';

class _Turn {
  _Turn.user(this.text) : fromUser = true, reply = null;
  _Turn.bot(AssistantReply this.reply) : fromUser = false, text = '';
  final bool fromUser;
  final String text;
  final AssistantReply? reply;
}

/// Voice + text assistant for floor operators.
///
/// Speak or type in Urdu, Roman Urdu or English. Gemini (on-device Nano when
/// available, cloud otherwise, rules when offline without Nano) turns the
/// words into a structured intent; the app validates and executes it. Readings
/// are read back and saved only after "haan / okay / theek hai".
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key, this.ai, this.voice, this.onHome});

  final HybridAi? ai;
  final VoiceIo? voice;

  /// Switches the shell to the Today tab ("open dashboard").
  final VoidCallback? onHome;

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen>
    with WidgetsBindingObserver {
  late final AssistantService _service;
  late final HybridAi _ai;
  late final VoiceIo _voice;
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _turns = <_Turn>[];
  bool _urdu = true;
  bool _listening = false;

  /// Live conversation: after each spoken reply the microphone opens again,
  /// like a phone call, until the operator goes quiet or taps stop.
  bool _live = false;
  int _silentTurns = 0;

  /// Gemini Live voice session (online only).
  late final LiveAssistant _gemini;
  bool _busy = false;
  String _heard = '';
  String _modelStatus = '…';

  @override
  void initState() {
    super.initState();
    _ai = widget.ai ?? createHybridAi();
    _voice = widget.voice ?? VoiceIo();
    final user = context.read<AuthProvider>().user;
    final conn = context.read<ConnectivityProvider>();
    _service = AssistantService(
      ai: _ai,
      isOnline: () async => conn.isOnline,
      store: AppAssistantStore(
        local: context.read<LocalStorageService>(),
        firestore: context.read<FirestoreService>(),
        thresholds: context.read<ThThresholdService>(),
        isOnline: () => conn.isOnline,
        userId: user?.id ?? '',
        userName: user?.username ?? '',
        entries: context.read<EntriesProvider>(),
      ),
    );
    _turns.add(
      _Turn.bot(
        const AssistantReply(
          en: 'Assalam o alaikum! Say a reading like "Peri Peri humidity 45", or ask "aaj meri koi entry miss to nahi hui?"',
          ur: 'السلام علیکم! ریڈنگ بولیں جیسے "پیری پیری ہیومیڈیٹی 45"، یا پوچھیں "آج میری کوئی انٹری مس تو نہیں ہوئی؟"',
          source: AnswerSource.rules,
        ),
      ),
    );
    _gemini = LiveAssistant(
      service: _service,
      onNavigate: (t) {
        if (mounted) _navigate(t);
      },
      onReply: (r) {
        if (!mounted) return;
        setState(() => _turns.add(_Turn.bot(r)));
        _scrollDown();
      },
    )..addListener(_onLiveChanged);
    _voice.warmUp().then((_) {
      if (!mounted || _voice.urduVoice || kIsWeb) return;
      final local = context.read<LocalStorageService>();
      if (local.getMeta('pma_urdu_voice_tip') == '1') return;
      local.setMeta('pma_urdu_voice_tip', '1');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 8),
          content: Text(
            'This phone has no Urdu voice, so replies are spoken in English. '
            'To hear Urdu: Settings › Text-to-speech › Google › Install voice data › Urdu.',
          ),
        ),
      );
    });
    _ai.status().then((s) {
      if (mounted) setState(() => _modelStatus = s);
    });
    final ai = _ai;
    if (ai is ChannelHybridAi) ai.statusChanges.addListener(_onModelStatus);
    PmaNav.tab.addListener(_onTabChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  /// Leaving the Assistant tab or the app ends listening, speech and Live, so
  /// the microphone never stays open behind another screen.
  void _quiet() {
    _live = false;
    _voice.stopListening();
    _voice.stopSpeaking();
    if (_gemini.active) _gemini.stop();
    if (mounted && _listening) setState(() => _listening = false);
  }

  void _onTabChanged() {
    if (PmaNav.tab.value != 1) _quiet();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _quiet();
    }
  }

  void _onModelStatus() {
    final ai = _ai;
    if (mounted && ai is ChannelHybridAi) {
      setState(() => _modelStatus = ai.statusChanges.value);
    }
  }

  String? get _modelName {
    final ai = _ai;
    return ai is ChannelHybridAi ? ai.modelName : null;
  }

  void _onLiveChanged() {
    if (!mounted) return;
    setState(() {});
    final err = _gemini.state == LiveState.error ? _gemini.error : null;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      _gemini.error = null;
    }
  }

  Future<void> _toggleGemini() async {
    if (_gemini.active) {
      await _gemini.stop();
      return;
    }
    if (_busy) return;
    _live = false;
    await _voice.stopListening();
    await _voice.stopSpeaking();
    if (mounted) setState(() => _listening = false);
    await _gemini.start();
  }

  @override
  void dispose() {
    PmaNav.tab.removeListener(_onTabChanged);
    WidgetsBinding.instance.removeObserver(this);
    final ai = _ai;
    if (ai is ChannelHybridAi) ai.statusChanges.removeListener(_onModelStatus);
    _gemini.removeListener(_onLiveChanged);
    _gemini.dispose();
    _voice.dispose();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _busy) return;
    _input.clear();
    // Keep typing without clicking the box again ("haan" after a read-back).
    _inputFocus.requestFocus();
    setState(() {
      _turns.add(_Turn.user(t));
      _busy = true;
      _heard = '';
    });
    _scrollDown();
    AssistantReply reply;
    try {
      reply = await _service.handle(t);
    } catch (e) {
      debugPrint('Assistant failed: $e');
      // Keep what was typed so it can be sent again.
      _input.text = t;
      reply = const AssistantReply(
        en: 'Something went wrong while saving. Nothing was lost; please try again.',
        ur: 'محفوظ کرتے وقت مسئلہ ہوا۔ کچھ ضائع نہیں ہوا، دوبارہ کوشش کریں۔',
        source: AnswerSource.rules,
      );
    }
    await _show(reply);
  }

  Future<void> _show(AssistantReply reply) async {
    if (!mounted) return;
    setState(() {
      _turns.add(_Turn.bot(reply));
      _busy = false;
    });
    _scrollDown();
    final nav = reply.navigate;
    if (nav != null && mounted) {
      // Leaving the screen ends the conversation; say the reply briefly.
      _live = false;
      _voice.say(_spoken(reply), urdu: _speakUrdu);
      _navigate(nav);
      return;
    }
    await _voice.say(_spoken(reply), urdu: _speakUrdu);
    if (_live && mounted) _listenOnce();
  }

  /// Urdu is spoken only when the phone has an Urdu voice; otherwise the
  /// English line is spoken and the Urdu one stays on screen.
  bool get _speakUrdu => _urdu && _voice.urduVoice;

  String _spoken(AssistantReply r) => r.text(_speakUrdu);

  void _navigate(NavTarget nav) {
    final section = nav.sectionId == null
        ? null
        : Sections.byId(nav.sectionId!);
    final Widget? page = switch (nav.screen) {
      'temp_humidity' when section != null => TempHumidityScreen(
        section: section,
      ),
      'entries' when section != null => SectionHomeScreen(section: section),
      'settings' => const SettingsScreen(),
      'extraction' => const ExtractionScreen(),
      'automations' => AutomationsScreen.withService(context),
      'analytics' => const AdvancedAnalyticsScreen(),
      _ => null,
    };
    if (nav.screen == 'dashboard') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      widget.onHome?.call();
      return;
    }
    if (page != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    }
  }

  Future<void> _toggleMic() async {
    if (_live || _listening) {
      _live = false;
      await _voice.stopListening();
      await _voice.stopSpeaking();
      if (mounted) setState(() => _listening = false);
      return;
    }
    _live = true;
    _silentTurns = 0;
    await _listenOnce();
  }

  Future<void> _listenOnce() async {
    if (!mounted || _busy) return;
    setState(() {
      _listening = true;
      _heard = '';
    });
    var sent = false;
    final ok = await _voice.listen(
      urdu: _urdu,
      onWords: (words, done) {
        if (!mounted) return;
        setState(() => _heard = words);
        if (done && !sent) {
          sent = true;
          setState(() => _listening = false);
          if (words.trim().isEmpty) {
            _endIfSilent();
          } else {
            _silentTurns = 0;
            _send(words);
          }
        }
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => _listening = false);
        // "no match" / timeout just means the operator said nothing.
        if (!sent) _endIfSilent();
      },
      onDone: () {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!ok && mounted) {
      _live = false;
      setState(() => _listening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Speech recognition is not available. Type instead.'),
        ),
      );
    }
  }

  /// One quiet turn re-opens the mic; two in a row end the conversation.
  void _endIfSilent() {
    _silentTurns++;
    if (_live && _silentTurns < 2) {
      _listenOnce();
    } else {
      _live = false;
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Dabba mirrors what the assistant is doing.
  DabbaMood _mood(bool online) {
    if (_gemini.active) {
      return switch (_gemini.state) {
        LiveState.connecting => DabbaMood.thinking,
        LiveState.speaking => DabbaMood.speaking,
        _ => DabbaMood.listening,
      };
    }
    if (_busy) return DabbaMood.thinking;
    if (_listening) return DabbaMood.listening;
    final last = _turns.isEmpty ? null : _turns.last.reply;
    if (last != null && last.statuses.values.contains('red')) {
      return DabbaMood.worried;
    }
    if (last != null && last.saved) return DabbaMood.happy;
    return DabbaMood.idle;
  }

  String _moodLine(bool online) {
    final u = _urdu;
    return switch (_mood(online)) {
      DabbaMood.thinking => u ? 'سوچ رہا ہوں…' : 'Thinking…',
      DabbaMood.listening => u ? 'میں سن رہا ہوں' : "I'm listening",
      DabbaMood.speaking =>
        u
            ? 'بول رہا ہوں — بیچ میں بول سکتے ہیں'
            : 'Talking — interrupt me anytime',
      DabbaMood.worried =>
        u ? 'یہ ویلیو سرخ حد سے اوپر ہے' : 'That value is over the red limit',
      DabbaMood.happy => u ? 'محفوظ ہو گیا!' : 'Saved!',
      _ =>
        online
            ? (u
                  ? 'میں ڈبہ ہوں۔ Live دبائیں اور بات کریں'
                  : "I'm Dabba. Tap Live and just talk")
            : (u ? 'آف لائن بھی کام کرتا ہوں' : 'I work offline too'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<ConnectivityProvider>().isOnline;
    final pending = _service.pending;
    return Scaffold(
      backgroundColor: Pma.canvas,
      appBar: AppBar(
        title: const Text('Dabba'),
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: Pma.heroGradient),
        ),
        actions: [
          _LiveButton(
            active: _gemini.active,
            // Not while a typed/spoken request is still being handled: both
            // paths share one assistant and its pending question.
            enabled: online && !_busy,
            onTap: _toggleGemini,
          ),
          _LangSwitch(urdu: _urdu, onChanged: (v) => setState(() => _urdu = v)),
        ],
      ),
      body: Column(
        children: [
          // One compact header: Dabba, what it is doing, and a single status
          // line (details on tap) instead of a row of chips.
          _DabbaHeader(
            mood: _mood(online),
            line: _moodLine(online),
            status: _StatusStrip(
              online: online,
              modelStatus: _modelStatus,
              modelName: _modelName,
              fastMode: _service.fastMode,
              batchCount: _service.batch?.length,
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              // Until the first message, tappable examples under the greeting.
              itemCount: _turns.length + (_turns.length == 1 ? 1 : 0),
              itemBuilder: (_, i) {
                if (i == _turns.length) {
                  return _Examples(urdu: _urdu, onTap: _busy ? null : _send);
                }
                final turn = _turns[i];
                if (turn.fromUser) return _UserBubble(turn.text);
                return _BotBubble(reply: turn.reply!, urdu: _urdu);
              },
            ),
          ),
          // Save/Cancel only when there is something complete to confirm;
          // while a section or packing detail is still missing the operator
          // answers by voice or text instead.
          if (pending != null &&
              pending.kind != PendingKind.needSection &&
              pending.kind != PendingKind.packingNeedInfo)
            _ConfirmBar(
              urdu: _urdu,
              busy: _busy,
              onYes: () async {
                setState(() => _busy = true);
                AssistantReply reply;
                try {
                  reply = await _service.confirmPending();
                } catch (e) {
                  debugPrint('Save failed: $e');
                  reply = const AssistantReply(
                    en: 'Could not save. The reading is still here; tap Save again.',
                    ur: 'محفوظ نہیں ہو سکا۔ ریڈنگ ابھی موجود ہے، دوبارہ محفوظ کریں دبائیں۔',
                    source: AnswerSource.rules,
                  );
                }
                await _show(reply);
              },
              onNo: () => _show(_service.cancelPending()),
            ),
          if (_listening || _heard.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _heard.isEmpty
                    ? (_urdu ? 'سن رہا ہوں…' : 'Listening…')
                    : _heard,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
          if (_gemini.active)
            _LivePanel(live: _gemini, urdu: _urdu, onStop: _gemini.stop)
          else
            _InputBar(
              controller: _input,
              focusNode: _inputFocus,
              listening: _listening,
              busy: _busy,
              urdu: _urdu,
              onMic: _toggleMic,
              onSend: () => _send(_input.text),
            ),
        ],
      ),
    );
  }
}

/// Example commands the operator can tap instead of typing.
class _Examples extends StatelessWidget {
  const _Examples({required this.urdu, required this.onTap});
  final bool urdu;
  final ValueChanged<String>? onTap;

  static const _en = [
    'Peri Peri humidity 45',
    'Any missed entries today?',
    "Today's report",
    'Why does humidity make chips soggy?',
  ];
  static const _roman = [
    'Peri Peri ki humidity 45 dal do',
    'Aaj meri koi entry miss to nahi hui?',
    'Aaj ki report kya hai',
    'Chips ki sheet kholo',
  ];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 8),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in urdu ? _roman : _en)
          ActionChip(
            avatar: const Icon(Icons.north_west, size: 14, color: Pma.ember),
            label: Text(t),
            labelStyle: const TextStyle(fontSize: 12.5, color: Pma.ink),
            backgroundColor: Colors.white,
            side: BorderSide(color: Pma.flame.withValues(alpha: 0.35)),
            shape: const StadiumBorder(),
            onPressed: onTap == null ? null : () => onTap!(t),
          ),
      ],
    ),
  );
}

class _LangSwitch extends StatelessWidget {
  const _LangSwitch({required this.urdu, required this.onChanged});
  final bool urdu;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const [
          ButtonSegment(value: true, label: Text('اردو')),
          ButtonSegment(value: false, label: Text('EN')),
        ],
        selected: {urdu},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.online,
    required this.modelStatus,
    required this.fastMode,
    this.modelName,
    this.batchCount,
  });
  final bool online;
  final String modelStatus;
  final String? modelName;
  final bool fastMode;
  final int? batchCount;

  String get _nano => switch (modelStatus) {
    'available' =>
      modelName == null || modelName!.isEmpty
          ? 'Gemini Nano 4 ready'
          : 'On-device: $modelName',
    'downloading' || 'downloadable' => 'Gemini Nano 4 downloading',
    'unsupported' => 'On-device AI: Android only',
    '…' => 'Checking on-device AI…',
    _ => 'No on-device model on this phone',
  };

  /// Which engine answers right now, in two words.
  String get _engine => modelStatus == 'available'
      ? 'On-device AI'
      : online
      ? 'Cloud AI'
      : 'Offline rules';

  void _details(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How Dabba is answering',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: Pma.ink,
              ),
            ),
            const SizedBox(height: 12),
            _Chip(
              icon: online ? Icons.cloud_done : Icons.cloud_off,
              label: online
                  ? 'Online: cloud Gemini through Firebase AI Logic'
                  : 'Offline: rules on the phone',
            ),
            const SizedBox(height: 8),
            _Chip(icon: Icons.memory, label: _nano),
            const SizedBox(height: 8),
            _Chip(
              icon: fastMode ? Icons.bolt : Icons.verified_user,
              label: fastMode
                  ? 'Fast mode: green readings save at once; others are read back'
                  : 'Confirm mode: every reading is read back first',
            ),
            if (batchCount != null) ...[
              const SizedBox(height: 8),
              _Chip(
                icon: Icons.playlist_add,
                label: 'Batch: $batchCount/${AssistantService.maxBatch}',
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Say "confirm kiya karo" or "ab se confirm ki zaroorat nahi" to switch modes.',
              style: TextStyle(color: Pma.inkSoft, fontSize: 12.5),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dot = online ? Pma.good : Pma.warn;
    return Semantics(
      button: true,
      label:
          'Status: ${online ? 'online' : 'offline'}, $_engine, ${fastMode ? 'fast mode' : 'confirm mode'}. Tap for details.',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _details(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$_engine · ${fastMode ? 'Fast' : 'Confirm'}${batchCount != null ? ' · Batch $batchCount' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Pma.inkSoft,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.expand_more_rounded,
                size: 16,
                color: Pma.inkSoft,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 16, color: AppColors.primaryDark),
      ),
      const SizedBox(width: 8),
      // Long descriptions wrap instead of being cut off.
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 13.5, height: 1.35),
        ),
      ),
    ],
  );
}

class SourceBadge extends StatelessWidget {
  const SourceBadge(this.source, {super.key});
  final AnswerSource source;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (source) {
      AnswerSource.onDevice => (AppColors.green, Icons.phone_android),
      AnswerSource.cloud => (AppColors.wafer, Icons.cloud),
      AnswerSource.rules => (AppColors.textSecondary, Icons.rule),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            source.label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10, left: 48),
      // Readable line length on desktop.
      constraints: const BoxConstraints(maxWidth: 560),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: Pma.heroGradient,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white)),
    ),
  );
}

class _BotBubble extends StatelessWidget {
  const _BotBubble({required this.reply, required this.urdu});
  final AssistantReply reply;
  final bool urdu;

  Color _statusColor(String s) => switch (s) {
    'green' => AppColors.green,
    'yellow' => AppColors.yellow,
    _ => AppColors.red,
  };

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10, right: 32),
        constraints: const BoxConstraints(maxWidth: 640),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: dark ? AppColors.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(Pma.radius),
          border: reply.pending != null
              ? Border.all(color: AppColors.primary, width: 1.5)
              : null,
          boxShadow: const [BoxShadow(color: AppColors.shadow, blurRadius: 8)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SourceBadge(reply.source),
                if (reply.saved) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.check_circle,
                    size: 16,
                    color: AppColors.green,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Directionality(
              textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
              child: Text(
                reply.text(urdu),
                style: const TextStyle(fontSize: 15, height: 1.4),
              ),
            ),
            if (reply.statuses.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: reply.statuses.entries
                    .map(
                      (e) => Chip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: _statusColor(
                          e.value,
                        ).withValues(alpha: 0.15),
                        side: BorderSide(color: _statusColor(e.value)),
                        label: Text(
                          '${e.key}: ${e.value}',
                          style: TextStyle(
                            fontSize: 12,
                            color: _statusColor(e.value),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.urdu,
    required this.busy,
    required this.onYes,
    required this.onNo,
  });
  final bool urdu;
  final bool busy;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: busy ? null : onNo,
            icon: const Icon(Icons.close),
            label: Text(urdu ? 'نہیں' : 'No'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: busy ? null : onYes,
            icon: const Icon(Icons.check),
            label: Text(urdu ? 'ہاں، محفوظ کریں' : 'Yes, save'),
          ),
        ),
      ],
    ),
  );
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.listening,
    required this.busy,
    required this.urdu,
    required this.onMic,
    required this.onSend,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool listening;
  final bool busy;
  final bool urdu;
  final VoidCallback onMic;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        children: [
          Expanded(
            // Urdu script is typed right-to-left; Roman Urdu and English stay
            // left-to-right.
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, v, _) => TextField(
                controller: controller,
                focusNode: focusNode,
                textDirection: RegExp(r'[؀-ۿ]').hasMatch(v.text)
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: urdu ? 'لکھیں یا بولیں…' : 'Type or speak…',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  suffixIcon: IconButton(
                    tooltip: urdu ? 'بھیجیں' : 'Send',
                    icon: const Icon(Icons.send),
                    onPressed: busy ? null : onSend,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FloatingActionButton(
            heroTag: 'pma-mic',
            tooltip: listening
                ? (urdu ? 'سننا بند کریں' : 'Stop listening')
                : (urdu ? 'بولیں' : 'Speak'),
            onPressed: busy ? null : onMic,
            backgroundColor: listening ? AppColors.red : Pma.ink,
            shape: const CircleBorder(),
            child: Icon(
              listening ? Icons.stop : Icons.mic,
              color: Colors.white,
            ),
          ),
        ],
      ),
    ),
  );
}

/// App-bar switch for Gemini Live. Needs internet; offline the regular
/// on-device / rules assistant keeps working.
class _LiveButton extends StatelessWidget {
  const _LiveButton({
    required this.active,
    required this.enabled,
    required this.onTap,
  });
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Tooltip(
      message: enabled
          ? 'Gemini Live: talk freely in Urdu or English'
          : 'Gemini Live needs internet. The offline assistant still works.',
      child: Material(
        color: active ? Colors.white : Colors.white.withValues(alpha: 0.18),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: enabled || active ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.graphic_eq,
                  size: 18,
                  color: active
                      ? Pma.ink
                      : (enabled ? Colors.white : Colors.white54),
                ),
                const SizedBox(width: 6),
                Text(
                  'Live',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: active
                        ? Pma.ink
                        : (enabled ? Colors.white : Colors.white54),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Shown instead of the input bar while Gemini Live runs: what the phone is
/// doing, the running transcript, and a stop button.
class _LivePanel extends StatelessWidget {
  const _LivePanel({
    required this.live,
    required this.urdu,
    required this.onStop,
  });
  final LiveAssistant live;
  final bool urdu;
  final VoidCallback onStop;

  String get _label => switch (live.state) {
    LiveState.connecting => urdu ? 'جڑ رہا ہے…' : 'Connecting…',
    LiveState.speaking =>
      urdu
          ? 'بول رہا ہے… (بیچ میں بول سکتے ہیں)'
          : 'Speaking… (you can interrupt)',
    _ => urdu ? 'سن رہا ہوں… بولیں' : 'Listening… just talk',
  };

  @override
  Widget build(BuildContext context) {
    final recent = live.lines.length > 4
        ? live.lines.sublist(live.lines.length - 4)
        : live.lines;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          gradient: Pma.heroGradient,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in recent)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${l.fromUser ? '🗣 ' : '✦ '}${l.text}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: l.fromUser ? Colors.white70 : Colors.white,
                    fontWeight: l.fromUser ? FontWeight.w400 : FontWeight.w600,
                  ),
                ),
              ),
            Row(
              children: [
                Dabba(
                  size: 44,
                  mood: switch (live.state) {
                    LiveState.speaking => DabbaMood.speaking,
                    LiveState.connecting => DabbaMood.thinking,
                    _ => DabbaMood.listening,
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Text(
                  'Gemini Live',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(width: 8),
                FloatingActionButton.small(
                  heroTag: 'pma-live-stop',
                  onPressed: onStop,
                  backgroundColor: Colors.white,
                  child: const Icon(Icons.stop, color: AppColors.red),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dabba and one line about what it is doing, above the conversation.
class _DabbaHeader extends StatelessWidget {
  const _DabbaHeader({
    required this.mood,
    required this.line,
    required this.status,
  });
  final DabbaMood mood;
  final String line;
  final Widget status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 16, 2),
    child: Row(
      children: [
        Dabba(mood: mood, size: 64),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  line,
                  key: ValueKey(line),
                  style: const TextStyle(
                    color: Pma.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              status,
            ],
          ),
        ),
      ],
    ),
  );
}

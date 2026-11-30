import 'package:flutter_test/flutter_test.dart';
import 'package:pma/assistant/assistant_intent.dart';
import 'package:pma/assistant/assistant_service.dart';
import 'package:pma/assistant/hybrid_ai.dart';
import 'package:pma/assistant/rules_parser.dart';
import 'package:pma/models/machine_model.dart';
import 'package:pma/models/packing_entry_model.dart';
import 'package:pma/models/product_model.dart';
import 'package:pma/models/temp_humidity_model.dart';
import 'package:pma/models/th_threshold_model.dart';

class FakeStore implements AssistantStore {
  final reports = <String, TempHumidityReport>{};
  final entries = <PackingEntryModel>[];
  final kv = <String, String>{};

  @override
  String get userId => 'u1';
  @override
  String get userName => 'operator1';
  @override
  List<PackingEntryModel> packingEntries() => entries;
  @override
  List<TempHumidityReport> thReports() => reports.values.toList();
  @override
  ThThreshold thresholdFor(String sectionId) => ThThreshold.defaults(sectionId);

  /// Fails the Nth save (1-based) to test retries; 0 = never.
  int failOnSave = 0;
  int saves = 0;
  @override
  Future<void> saveThReport(TempHumidityReport r) async {
    saves++;
    if (saves == failOnSave) throw StateError('disk full');
    reports[r.id] = r;
  }

  @override
  Future<void> deleteThReport(String id) async => reports.remove(id);
  @override
  String? meta(String key) => kv[key];
  @override
  Future<void> setMeta(String key, String value) async => kv[key] = value;

  final productList = <ProductModel>[
    const ProductModel(
      id: 'p1',
      name: 'Masala Chips',
      section: 'chips',
      price: 20,
      weightGrams: 50,
      moistureMax: 1.7,
      moistureYellowMax: 2.0,
      expiryDays: 120,
    ),
    const ProductModel(
      id: 'p2',
      name: 'Cheese Chips',
      section: 'chips',
      price: 30,
      weightGrams: 70,
      moistureMax: 1.7,
      moistureYellowMax: 2.0,
      expiryDays: 120,
    ),
  ];
  final machineList = <MachineModel>[
    const MachineModel(id: 'm3', number: 3, section: 'chips'),
  ];
  @override
  List<ProductModel> products() => productList;
  @override
  List<MachineModel> machines() => machineList;
  @override
  Future<String> savePackingEntry(PackingEntryModel e) async {
    final id = 'e${entries.length + 1}';
    entries.add(e.copyWith(id: id));
    return id;
  }

  @override
  Future<void> deletePackingEntry(String id) async =>
      entries.removeWhere((e) => e.id == id);
}

/// No on-device model and no network: everything goes through the rules.
class OfflineAi implements HybridAi {
  @override
  bool get onDeviceReady => false;

  @override
  bool get available => false;
  @override
  Future<String> status() async => 'unsupported';
  @override
  Future<HybridAnswer?> parseIntent(
    String text, {
    required DateTime now,
  }) async => null;
  @override
  Future<HybridAnswer?> generate(
    String prompt, {
    bool cloudOnly = false,
  }) async => null;
}

class ScriptedAi extends OfflineAi {
  ScriptedAi(this.json, this.source);
  final String json;
  final AnswerSource source;
  @override
  bool get available => true;
  @override
  Future<HybridAnswer?> parseIntent(
    String text, {
    required DateTime now,
  }) async => HybridAnswer(json, source);
}

PackingEntryModel entry(DateTime at, {String op = 'u1'}) => PackingEntryModel(
  id: 'e${at.microsecondsSinceEpoch}',
  machineId: 'm1',
  machineNumber: 1,
  section: 'chips',
  productId: 'p1',
  productName: 'Test chips',
  price: 20,
  shift: 'morning',
  operatorId: op,
  operatorName: op == 'u1' ? 'operator1' : 'someone',
  dateCodingManufacture: at,
  dateCodingExpiry: at,
  grossWeight: 20,
  weightStatus: 'pass',
  printingStatus: 'pass',
  leakageStatus: 'pass',
  moistureStatus: 'pass',
  createdAt: at,
  updatedAt: at,
);

void main() {
  const rules = RulesParser();

  group('RulesParser', () {
    test('Roman Urdu humidity with section', () {
      final i = rules.parse('Peri Peri section ki humidity 45 dal do');
      expect(i.type, IntentType.addThReading);
      expect(i.section, 'peri_peri');
      expect(i.humidity, 45);
      expect(i.temperature, isNull);
      expect(i.source, AnswerSource.rules);
    });

    test('Urdu number words and both values', () {
      final i = rules.parse(
        'chips ki humidity paintalis aur temperature pachees degree',
      );
      expect(i.section, 'chips');
      expect(i.humidity, 45);
      expect(i.temperature, 25);
    });

    test('humidity first then temperature keeps each value', () {
      final i = rules.parse(
        'aj ki nimko humidity 30 or temperature 25 degree dal do',
      );
      expect(i.humidity, 30);
      expect(i.temperature, 25);
    });

    test('Urdu script digits and words', () {
      final i = rules.parse('ویفر کی نمی پینتالیس');
      expect(i.type, IntentType.addThReading);
      expect(i.section, 'wafer');
      expect(i.humidity, 45);
    });

    test('count, missing and open intents', () {
      expect(
        rules.parse('aaj main ne kitni entries ki?').type,
        IntentType.countEntries,
      );
      expect(
        rules.parse('aaj meri koi entry miss to nahi hui?').type,
        IntentType.findMissingEntries,
      );
      final open = rules.parse('Peri Peri ki sheet kholo');
      expect(open.type, IntentType.openScreen);
      expect(open.section, 'peri_peri');
      expect(open.screen, 'entries');
    });

    test('confirmation replies', () {
      expect(rules.confirmReply('haan').kind, ConfirmKind.yes);
      expect(rules.confirmReply('theek hai').kind, ConfirmKind.yes);
      expect(rules.confirmReply('nahi').kind, ConfirmKind.no);
      final c = rules.confirmReply('nahi 48 karo');
      expect(c.kind, ConfirmKind.correct);
      expect(c.value, 48);
    });

    test('fast mode voice command', () {
      expect(rules.fastModeCommand('ab se confirm ki zaroorat nahi'), isTrue);
      expect(rules.fastModeCommand('confirm kiya karo'), isFalse);
      expect(rules.fastModeCommand('humidity 40'), isNull);
    });
  });

  group('AssistantIntent JSON', () {
    test('parses model JSON and normalizes section', () {
      final i = AssistantIntent.tryParseJson(
        '{"intent":"add_th_reading","section":"Peri Peri","humidity":45,"confidence":0.9}',
        AnswerSource.onDevice,
      )!;
      expect(i.type, IntentType.addThReading);
      expect(i.section, 'peri_peri');
      expect(i.humidity, 45);
      expect(i.source, AnswerSource.onDevice);
    });

    test('rejects non JSON', () {
      expect(AssistantIntent.tryParseJson('sorry', AnswerSource.cloud), isNull);
    });
  });

  group('AssistantService', () {
    late FakeStore store;
    late AssistantService svc;
    final now = DateTime(2026, 11, 24, 10, 30);

    setUp(() async {
      store = FakeStore();
      svc = AssistantService(store: store, ai: OfflineAi(), clock: () => now);
      // These tests cover confirm mode; fast mode is the default.
      await store.setMeta(AssistantService.fastModeKey, '0');
    });

    test(
      'a failed save keeps the reading pending so Save can be retried',
      () async {
        await svc.handle('chips humidity 45');
        store.failOnSave = 1;
        await expectLater(svc.confirmPending(), throwsStateError);
        expect(svc.pending?.kind, PendingKind.thReading);
        final r = await svc.confirmPending();
        expect(r.saved, isTrue);
        expect(store.reports, hasLength(1));
      },
    );

    test(
      'a batch that fails halfway resumes from the first unsaved reading',
      () async {
        await svc.handle('batch shuru karo');
        await svc.handle('chips humidity 41');
        await svc.handle('wafer humidity 42');
        await svc.handle('nimko humidity 43');
        await svc.handle('bas');
        expect(svc.pending?.kind, PendingKind.batchReview);
        store.failOnSave = 2;
        await expectLater(svc.confirmPending(), throwsStateError);
        expect(
          svc.pending?.batch,
          hasLength(2),
          reason: 'the first reading was saved',
        );
        await svc.confirmPending();
        expect(store.reports, hasLength(3));
      },
    );

    test(
      'cancelling after a partial batch says how many were already saved',
      () async {
        await svc.handle('batch shuru karo');
        await svc.handle('chips humidity 41');
        await svc.handle('wafer humidity 42');
        await svc.handle('bas');
        store.failOnSave = 2;
        await expectLater(svc.confirmPending(), throwsStateError);
        final r = svc.cancelPending();
        expect(r.en, contains('1 reading was already saved'));
      },
    );

    group('input limits (boundary values)', () {
      test('humidity 0 and 100 are accepted, 101 is rejected', () async {
        expect(
          (await svc.handle('chips humidity 0')).pending?.kind,
          PendingKind.thReading,
        );
        svc.cancelPending();
        expect(
          (await svc.handle('chips humidity 100')).pending?.kind,
          PendingKind.thReading,
        );
        svc.cancelPending();
        final r = await svc.handle('chips humidity 101');
        expect(r.pending, isNull);
        expect(r.en, contains('between 0 and 100'));
      });

      test(
        'temperature 70 is accepted, 71 is rejected as impossible',
        () async {
          expect(
            (await svc.handle('chips temperature 70')).pending?.kind,
            PendingKind.thReading,
          );
          svc.cancelPending();
          final r = await svc.handle('chips temperature 71');
          expect(r.pending, isNull);
          expect(r.en, contains('not a possible room reading'));
        },
      );

      test(
        'batch dictation closes for review at exactly 20 readings',
        () async {
          await svc.handle('batch shuru karo');
          AssistantReply? last;
          for (var i = 1; i <= AssistantService.maxBatch; i++) {
            last = await svc.handle('chips humidity 45');
            if (i < AssistantService.maxBatch) {
              expect(last.pending?.kind, isNot(PendingKind.batchReview));
            }
          }
          expect(last!.pending?.kind, PendingKind.batchReview);
          expect(
            store.reports,
            isEmpty,
            reason: 'nothing is saved before the read-back is confirmed',
          );
        },
      );
    });

    test('fast mode is on by default', () {
      expect(
        AssistantService(
          store: FakeStore(),
          ai: OfflineAi(),
          clock: () => now,
        ).fastMode,
        isTrue,
      );
    });

    test('reading is read back and saved only after haan', () async {
      final r1 = await svc.handle('Peri Peri section ki humidity 45 dal do');
      expect(r1.pending?.kind, PendingKind.thReading);
      expect(store.reports, isEmpty);
      expect(r1.statuses['humidity'], 'green');

      final r2 = await svc.handle('haan');
      expect(r2.saved, isTrue);
      final saved = store.reports.values.single;
      expect(saved.sectionId, 'peri_peri');
      expect(saved.shift, 'morning');
      expect(saved.rows.single.humidity, 45);
      expect(saved.rows.single.confirmedBy, 'operator1');
      expect(saved.rows.single.source, 'assistant:rules');
    });

    test('nahi cancels', () async {
      await svc.handle('chips humidity 45');
      final r = await svc.handle('nahi');
      expect(r.saved, isFalse);
      expect(svc.pending, isNull);
      expect(store.reports, isEmpty);
    });

    test('nahi 48 karo corrects and re-confirms', () async {
      await svc.handle('chips humidity 45');
      final r = await svc.handle('nahi 48 karo');
      expect(r.pending?.draft?.humidity, 48);
      expect(store.reports, isEmpty);
      await svc.handle('okay');
      expect(store.reports.values.single.rows.single.humidity, 48);
    });

    test('asks for a section when none was said', () async {
      final r = await svc.handle('humidity 40 dal do');
      expect(r.pending?.kind, PendingKind.needSection);
      final r2 = await svc.handle('nimko');
      expect(r2.pending?.draft?.sectionId, 'nimko');
    });

    test('out of range humidity is rejected', () async {
      final r = await svc.handle('chips humidity 140');
      expect(r.pending, isNull);
      expect(store.reports, isEmpty);
    });

    test('fast mode saves safe values but still confirms red', () async {
      await store.setMeta(AssistantService.fastModeKey, '1');
      final safe = await svc.handle('chips humidity 45');
      expect(safe.saved, isTrue);
      final red = await svc.handle('chips humidity 70');
      expect(red.saved, isFalse);
      expect(red.pending?.kind, PendingKind.thReading);
    });

    test('fast mode still confirms yellow values', () async {
      await store.setMeta(AssistantService.fastModeKey, '1');
      final yellow = await svc.handle('chips humidity 53');
      expect(yellow.saved, isFalse);
      expect(yellow.pending?.kind, PendingKind.thReading);
    });

    test('fast mode voice toggle needs confirmation', () async {
      final r = await svc.handle('ab se confirm ki zaroorat nahi');
      expect(r.pending?.kind, PendingKind.fastModeOn);
      expect(svc.fastMode, isFalse);
      await svc.handle('haan');
      expect(svc.fastMode, isTrue);
    });

    test('undo removes the last saved reading after confirmation', () async {
      await svc.handle('chips humidity 45');
      await svc.handle('haan');
      expect(store.reports, hasLength(1));
      final ask = await svc.handle('undo');
      expect(ask.pending?.kind, PendingKind.undo);
      await svc.handle('haan');
      expect(store.reports, isEmpty);
    });

    test('missing entries uses the schedule and only started shifts', () async {
      await store.setMeta(
        AssistantService.scheduleKey,
        const ThSchedule(
          sectionIds: ['chips', 'nimko'],
          shifts: ['morning', 'night'],
        ).toJson(),
      );
      var miss = svc.missingReadings(now);
      expect(miss.map((m) => m.sectionId), [
        'chips',
        'nimko',
      ]); // night not started
      await svc.handle('chips humidity 45 temperature 30');
      await svc.handle('haan');
      miss = svc.missingReadings(now);
      expect(miss.single.sectionId, 'nimko');
      final r = await svc.handle('aaj koi entry miss to nahi hui');
      expect(r.en, contains('Nimko'));
    });

    test('count entries counts only my entries today', () async {
      store.entries.addAll([
        entry(now),
        entry(now.subtract(const Duration(hours: 1))),
        entry(now, op: 'other'),
        entry(now.subtract(const Duration(days: 1))),
      ]);
      await svc.handle('chips temperature 30');
      await svc.handle('haan');
      final r = await svc.handle('aaj main ne kitni entries ki?');
      expect(r.en, contains('2 packing entries'));
      expect(r.en, contains('1 temperature/humidity reading'));
    });

    test('batch dictation reads back once and saves all on haan', () async {
      await svc.handle('batch shuru karo');
      expect(svc.batch, isEmpty);
      await svc.handle('chips humidity 45');
      await svc.handle('nimko temperature 30');
      final noSection = await svc.handle('humidity 40');
      expect(noSection.en, contains('section'));
      await svc.handle('wafer humidity paintalis');
      expect(store.reports, isEmpty);
      final review = await svc.handle('bas');
      expect(review.pending?.kind, PendingKind.batchReview);
      expect(review.pending?.batch, hasLength(3));
      expect(review.en, startsWith('3 readings'));

      final fixed = await svc.handle('number 2 temperature 32');
      expect(fixed.pending?.batch[1].temperature, 32);
      final removed = await svc.handle('number 3 hatao');
      expect(removed.pending?.batch, hasLength(2));

      final saved = await svc.handle('haan');
      expect(saved.saved, isTrue);
      expect(store.reports, hasLength(2));
      final nimko = store.reports.values.firstWhere(
        (r) => r.sectionId == 'nimko',
      );
      expect(nimko.rows.single.temperature, 32);
      expect(nimko.rows.single.confirmedBy, 'operator1');
    });

    test('batch item number out of range is reported', () async {
      await svc.handle('batch mode');
      await svc.handle('chips humidity 45');
      await svc.handle('done');
      final r = await svc.handle('number 5 humidity 40');
      expect(r.en, contains('no item 5'));
      expect(svc.pending?.kind, PendingKind.batchReview);
    });

    test('daily summary uses local facts offline', () async {
      expect(
        rules.parse('aaj ki report kya hai').type,
        IntentType.dailySummary,
      );
      await svc.handle('chips humidity 70');
      await svc.handle('haan');
      final r = await svc.handle('aaj ki report kya hai');
      expect(r.source, AnswerSource.rules);
      expect(
        r.en,
        contains('1 temperature/humidity readings (1 above the red limit)'),
      );
    });

    test('daily summary is phrased by the model when available', () async {
      final ai = _SummaryAi();
      final s = AssistantService(store: store, ai: ai, clock: () => now);
      final r = await s.handle('aaj ki report kya hai');
      expect(r.source, AnswerSource.onDevice);
      expect(r.en, 'All quiet today.');
      expect(r.ur, 'آج سب ٹھیک رہا۔');
      expect(ai.prompt, contains('0 packing checks'));
    });

    test(
      'clear commands are answered on the phone without waiting for a model',
      () async {
        final ai = ScriptedAi('{"intent":"unknown"}', AnswerSource.cloud);
        final s = AssistantService(store: store, ai: ai, clock: () => now);
        final r = await s.handle('how many entries did I make today');
        expect(r.source, AnswerSource.rules);
      },
    );

    test(
      'unclear commands go to the model and its source is reported',
      () async {
        final cloud = AssistantService(
          store: store,
          ai: ScriptedAi(
            '{"intent":"count_entries","period":"today"}',
            AnswerSource.cloud,
          ),
          clock: () => now,
        );
        final r = await cloud.handle('what did I get done on the line');
        expect(r.source, AnswerSource.cloud);
      },
    );

    test('offline without Nano skips the model', () async {
      final s = AssistantService(
        store: store,
        ai: ScriptedAi(
          '{"intent":"count_entries","period":"today"}',
          AnswerSource.cloud,
        ),
        clock: () => now,
        isOnline: () async => false,
      );
      final r = await s.handle('what did I get done on the line');
      expect(r.source, AnswerSource.rules);
    });

    test(
      'a general question is answered by the model in English and Urdu',
      () async {
        final ai = _SummaryAi();
        final s = AssistantService(store: store, ai: ai, clock: () => now);
        final r = await s.handle('why does high humidity make chips soggy');
        expect(r.source, AnswerSource.onDevice);
        expect(r.en, 'All quiet today.');
        expect(ai.prompt, contains('why does high humidity make chips soggy'));
        expect(ai.prompt, contains('cannot save'));
        expect(r.pending, isNull);
      },
    );

    test(
      'a general question offline without Nano gets the help text',
      () async {
        final s = AssistantService(
          store: store,
          ai: _SummaryAi(),
          clock: () => now,
          isOnline: () async => false,
        );
        final r = await s.handle('why does high humidity make chips soggy');
        expect(r.en, startsWith('Sorry, I did not understand'));
      },
    );
  });

  group('voice packing checks', () {
    late FakeStore store;
    late AssistantService s;
    setUp(() {
      store = FakeStore();
      s = AssistantService(
        store: store,
        ai: OfflineAi(),
        isOnline: () async => false,
      );
    });

    test('a full sentence is read back and saved only after haan', () async {
      final r = await s.handle(
        'chips machine 3 masala weight 50 51 49 50 leakage theek printing theek',
      );
      expect(r.pending?.kind, PendingKind.packingReview);
      expect(r.en, contains('machine 3'));
      expect(r.en, contains('Masala Chips'));
      expect(store.entries, isEmpty);
      final saved = await s.handle('haan');
      expect(saved.saved, isTrue);
      expect(store.entries.single.pouch4Weight, 50);
      expect(store.entries.single.weightStatus, 'green');
      expect(store.entries.single.machineId, 'm3');
    });

    test('missing details are asked one by one', () async {
      var r = await s.handle('chips packing check weight 50 50');
      expect(r.pending?.kind, PendingKind.packingNeedInfo);
      expect(r.en, contains('product'));
      r = await s.handle('masala');
      expect(r.en, contains('machine'));
      r = await s.handle('machine 3');
      expect(r.pending?.kind, PendingKind.packingReview);
    });

    test('an unknown machine number is asked again', () async {
      final r = await s.handle('chips machine 9 masala weight 50');
      expect(r.pending?.kind, PendingKind.packingNeedInfo);
      expect(r.en, contains('machine'));
    });

    test(
      'last entry and catalogue questions are answered on the phone',
      () async {
        await s.handle(
          'chips machine 3 masala weight 50 leakage theek printing theek',
        );
        await s.handle('haan');
        final last = await s.handle('aakhri entry kya thi');
        expect(last.en, contains('machine 3'));
        final products = await s.handle('chips ki kaun si products hain');
        expect(products.en, contains('Masala Chips'));
        final machines = await s.handle('kitni machines hain');
        expect(machines.en, startsWith('1 machines'));
      },
    );

    test('leakage found makes the check red and undo removes it', () async {
      await s.handle(
        'chips machine 3 masala weight 50 leakage hai printing theek',
      );
      final saved = await s.handle('haan');
      expect(saved.statuses['leakage'], 'red');
      expect(store.entries.single.leakageStatus, 'red');
      await s.handle('undo');
      await s.handle('haan');
      expect(store.entries, isEmpty);
    });
  });
}

class _SummaryAi extends OfflineAi {
  String prompt = '';
  @override
  bool get available => true;
  @override
  Future<HybridAnswer?> generate(
    String prompt, {
    bool cloudOnly = false,
  }) async {
    this.prompt = prompt;
    return const HybridAnswer(
      'Line 1: All quiet today.\nLine 2: آج سب ٹھیک رہا۔',
      AnswerSource.onDevice,
    );
  }
}

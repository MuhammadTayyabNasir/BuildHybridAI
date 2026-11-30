import 'package:flutter_test/flutter_test.dart';
import 'package:pma/assistant/assistant_intent.dart';
import 'package:pma/assistant/hybrid_ai.dart';
import 'package:pma/models/packing_entry_model.dart';
import 'package:pma/models/th_threshold_model.dart';
import 'package:pma/presentation/weekly_report.dart';

PackingEntryModel e(
  DateTime at, {
  String weight = 'pass',
  String section = 'chips',
}) => PackingEntryModel(
  id: 'e${at.microsecondsSinceEpoch}$section$weight',
  machineId: 'm1',
  machineNumber: 1,
  section: section,
  productId: 'p1',
  productName: 'Chips Masala',
  price: 20,
  shift: 'morning',
  operatorId: 'u1',
  operatorName: 'op',
  dateCodingManufacture: at,
  dateCodingExpiry: at,
  grossWeight: 20,
  weightStatus: weight,
  printingStatus: 'pass',
  leakageStatus: 'pass',
  moistureStatus: 'pass',
  createdAt: at,
  updatedAt: at,
);

class _Ai implements HybridAi {
  _Ai(this.reply);
  final String reply;
  @override
  bool get available => true;
  @override
  bool get onDeviceReady => false;
  @override
  Future<String> status() async => 'cloud';
  @override
  Future<HybridAnswer?> parseIntent(
    String text, {
    required DateTime now,
  }) async => null;
  @override
  Future<HybridAnswer?> generate(
    String prompt, {
    bool cloudOnly = false,
  }) async => HybridAnswer(reply, AnswerSource.cloud);
}

void main() {
  final mon = DateTime(2026, 11, 23); // a Monday
  final entries = [
    e(mon.add(const Duration(hours: 9))),
    e(mon.add(const Duration(days: 1, hours: 9)), weight: 'fail'),
    e(mon.add(const Duration(days: 2, hours: 9)), section: 'wafer'),
    e(mon.subtract(const Duration(days: 3)), weight: 'fail'), // previous week
  ];
  WeeklyStats stats() => WeeklyStats.compute(
    start: mon.add(const Duration(days: 3)),
    entries: entries,
    reports: const [],
    threshold: ThThreshold.defaults,
  );

  test('weekStart is Monday', () {
    expect(weekStart(DateTime(2026, 11, 29, 15)), mon);
  });

  test('counts only the chosen week and compares with the previous one', () {
    final s = stats();
    expect(s.checks, 3);
    expect(s.passed, 2);
    expect(s.prevChecks, 1);
    expect(s.defects['Weight'], 1);
    expect(s.checksPerDay.take(3), [1, 1, 1]);
    expect(s.weakestSection, 'chips');
  });

  test(
    'falls back to template slides when the model reply is not JSON',
    () async {
      final deck = await WeeklyDeck.build(stats(), _Ai('sorry'));
      expect(deck.source, AnswerSource.rules);
      expect(deck.slides, hasLength(7));
      expect(deck.slides.first.bullets.first, contains('3 packing checks'));
    },
  );

  test('uses the model wording when it returns valid slides', () async {
    final json =
        '{"slides":[${List.generate(7, (i) => '{"id":"${['kpis', 'dailyChecks', 'defects', 'sections', 'environment', 'products', 'actions'][i]}","title":"T$i","bullets":["b$i"],"notes":"n$i"}').join(',')}]}';
    final deck = await WeeklyDeck.build(stats(), _Ai('```json\n$json\n```'));
    expect(deck.source, AnswerSource.cloud);
    expect(deck.slides[2].title, 'T2');
    expect(deck.slides[6].notes, 'n6');
    expect(deck.slides[2].chart, SlideChart.defects);
  });

  test('Urdu deck uses Urdu templates and asks the model for Urdu', () async {
    final deck = await WeeklyDeck.build(stats(), _Ai('not json'), urdu: true);
    expect(deck.urdu, isTrue);
    expect(deck.slides.first.title, 'ہفتے کا خلاصہ');
    expect(deck.slides.first.bullets.first, contains('پیکنگ چیکس'));
  });

  test(
    'a slide with an invented number falls back to the computed wording',
    () async {
      final ids = [
        'kpis',
        'dailyChecks',
        'defects',
        'sections',
        'environment',
        'products',
        'actions',
      ];
      final json =
          '{"slides":[${List.generate(7, (i) => '{"id":"${ids[i]}","title":"T$i","bullets":["${i == 0 ? '999 checks this week' : 'b$i'}"],"notes":"n$i"}').join(',')}]}';
      final deck = await WeeklyDeck.build(stats(), _Ai(json));
      expect(deck.slides[0].bullets.join(), isNot(contains('999')));
      expect(
        deck.slides[0].bullets.first,
        contains('3 packing checks'),
        reason: 'template from WeeklyStats',
      );
      expect(
        deck.slides[1].title,
        'T1',
        reason: 'grounded slides keep the model wording',
      );
    },
  );
}

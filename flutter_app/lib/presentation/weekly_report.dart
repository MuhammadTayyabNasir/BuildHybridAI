import 'dart:convert';

import '../assistant/hybrid_ai.dart';
import '../assistant/assistant_intent.dart';
import '../core/constants/sections.dart';
import '../models/packing_entry_model.dart';
import '../models/temp_humidity_model.dart';
import '../models/th_threshold_model.dart';

/// Monday 00:00 of the week that contains [d].
DateTime weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

/// Deterministic numbers for one week (Mon–Sun), computed on the phone. The
/// model never invents numbers: it only words the slides around these.
class WeeklyStats {
  WeeklyStats._({
    required this.start,
    required this.checks,
    required this.passed,
    required this.prevChecks,
    required this.prevPassRate,
    required this.defects,
    required this.prevDefects,
    required this.checksPerDay,
    required this.passRatePerDay,
    required this.sectionPassRate,
    required this.sectionChecks,
    required this.readings,
    required this.redReadings,
    required this.sectionAvgTemp,
    required this.sectionAvgHum,
    required this.topProducts,
  });

  final DateTime start;
  DateTime get end => start.add(const Duration(days: 6));
  final int checks;
  final int passed;
  final int prevChecks;
  final double? prevPassRate;

  /// Failed or warning results per check: weight, leakage, printing, moisture.
  final Map<String, int> defects;
  final Map<String, int> prevDefects;
  final List<double> checksPerDay;
  final List<double> passRatePerDay;
  final Map<String, double> sectionPassRate;
  final Map<String, int> sectionChecks;
  final int readings;
  final int redReadings;
  final Map<String, double> sectionAvgTemp;
  final Map<String, double> sectionAvgHum;

  /// (product, checks, pass %) with the most checks this week.
  final List<(String, int, double)> topProducts;

  double get passRate => checks == 0 ? 0 : passed / checks * 100;
  bool get isEmpty => checks == 0 && readings == 0;

  String? get weakestSection {
    final s =
        sectionPassRate.entries
            .where((e) => (sectionChecks[e.key] ?? 0) > 0)
            .toList()
          ..sort((a, b) => a.value.compareTo(b.value));
    return s.isEmpty ? null : s.first.key;
  }

  String? get topDefect {
    final d = defects.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return d.isEmpty ? null : d.first.key;
  }

  static bool _ok(String s) =>
      const {'pass', 'green', 'ok', 'okay', 'na', ''}.contains(s.toLowerCase());

  static bool _passedAll(PackingEntryModel e) =>
      _ok(e.weightStatus) &&
      _ok(e.printingStatus) &&
      _ok(e.leakageStatus) &&
      _ok(e.moistureStatus);

  static Map<String, int> _defects(Iterable<PackingEntryModel> list) => {
    'Weight': list.where((e) => !_ok(e.weightStatus)).length,
    'Leakage': list.where((e) => !_ok(e.leakageStatus)).length,
    'Printing': list.where((e) => !_ok(e.printingStatus)).length,
    'Moisture': list.where((e) => !_ok(e.moistureStatus)).length,
  };

  factory WeeklyStats.compute({
    required DateTime start,
    required List<PackingEntryModel> entries,
    required List<TempHumidityReport> reports,
    required ThThreshold Function(String sectionId) threshold,
  }) {
    final s = weekStart(start);
    final e = s.add(const Duration(days: 7));
    final ps = s.subtract(const Duration(days: 7));
    bool inWeek(DateTime t, DateTime a, DateTime b) =>
        !t.isBefore(a) && t.isBefore(b);

    final week = entries.where((x) => inWeek(x.createdAt, s, e)).toList();
    final prev = entries.where((x) => inWeek(x.createdAt, ps, s)).toList();

    final perDay = List<double>.filled(7, 0);
    final passDay = List<double>.filled(7, 0);
    final passCount = List<int>.filled(7, 0);
    for (final x in week) {
      final i = x.createdAt.difference(s).inDays.clamp(0, 6);
      perDay[i]++;
      if (_passedAll(x)) passCount[i]++;
    }
    for (var i = 0; i < 7; i++) {
      passDay[i] = perDay[i] == 0 ? 0 : passCount[i] / perDay[i] * 100;
    }

    final secRate = <String, double>{};
    final secChecks = <String, int>{};
    for (final sec in Sections.all) {
      final l = week.where((x) => x.section == sec.id).toList();
      secChecks[sec.id] = l.length;
      secRate[sec.id] = l.isEmpty
          ? 0
          : l.where(_passedAll).length / l.length * 100;
    }

    final products = <String, List<PackingEntryModel>>{};
    for (final x in week) {
      products.putIfAbsent(x.productName, () => []).add(x);
    }
    final top =
        products.entries
            .map(
              (p) => (
                p.key,
                p.value.length,
                p.value.where(_passedAll).length / p.value.length * 100,
              ),
            )
            .toList()
          ..sort((a, b) => b.$2.compareTo(a.$2));

    var readings = 0, red = 0;
    final temps = <String, List<double>>{}, hums = <String, List<double>>{};
    for (final r in reports.where((r) => inWeek(r.date, s, e))) {
      final th = threshold(r.sectionId);
      for (final row in r.rows) {
        readings++;
        final t = row.temperature, h = row.humidity;
        if (t != null) temps.putIfAbsent(r.sectionId, () => []).add(t);
        if (h != null) hums.putIfAbsent(r.sectionId, () => []).add(h);
        if ((t != null && th.classifyTemp(t) == 'red') ||
            (h != null && th.classifyHumidity(h) == 'red')) {
          red++;
        }
      }
    }
    double avg(List<double> v) => v.reduce((a, b) => a + b) / v.length;

    return WeeklyStats._(
      start: s,
      checks: week.length,
      passed: week.where(_passedAll).length,
      prevChecks: prev.length,
      prevPassRate: prev.isEmpty
          ? null
          : prev.where(_passedAll).length / prev.length * 100,
      defects: _defects(week),
      prevDefects: _defects(prev),
      checksPerDay: perDay,
      passRatePerDay: passDay,
      sectionPassRate: secRate,
      sectionChecks: secChecks,
      readings: readings,
      redReadings: red,
      sectionAvgTemp: {for (final t in temps.entries) t.key: avg(t.value)},
      sectionAvgHum: {for (final h in hums.entries) h.key: avg(h.value)},
      topProducts: top.take(5).toList(),
    );
  }

  /// Name-free numbers sent to the model.
  Map<String, Object?> toJson() => {
    'week': '${_d(start)} to ${_d(end)}',
    'packingChecks': checks,
    'passRatePercent': passRate.round(),
    'previousWeekChecks': prevChecks,
    'previousWeekPassRatePercent': prevPassRate?.round(),
    'defects': defects,
    'previousWeekDefects': prevDefects,
    'checksPerDayMonToSun': checksPerDay.map((v) => v.round()).toList(),
    'sectionPassRatePercent': {
      for (final e in sectionPassRate.entries)
        if ((sectionChecks[e.key] ?? 0) > 0)
          Sections.byId(e.key).name: e.value.round(),
    },
    'temperatureHumidityReadings': readings,
    'readingsAboveRedLimit': redReadings,
    'topProducts': [
      for (final p in topProducts)
        {'product': p.$1, 'checks': p.$2, 'passRatePercent': p.$3.round()},
    ],
  };

  static String _d(DateTime d) => '${d.day} ${_months[d.month - 1]}';
  static String label3(int month) => _months[month - 1];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String get label => '${_d(start)} – ${_d(end)} ${end.year}';
}

/// Which chart a slide shows (drawn by the app from [WeeklyStats]).
enum SlideChart {
  kpis,
  dailyChecks,
  defects,
  sections,
  environment,
  products,
  none,
}

class DeckSlide {
  const DeckSlide({
    required this.chart,
    required this.title,
    required this.bullets,
    required this.notes,
  });
  final SlideChart chart;
  final String title;
  final List<String> bullets;

  /// What Dabba says while presenting this slide (speaker notes in the PPTX).
  final String notes;
}

class WeeklyDeck {
  const WeeklyDeck({
    required this.stats,
    required this.slides,
    required this.source,
    this.urdu = false,
  });
  final WeeklyStats stats;
  final List<DeckSlide> slides;
  final AnswerSource source;

  /// Slides and narration in Urdu script (right-to-left) instead of English.
  final bool urdu;

  static const _order = [
    SlideChart.kpis,
    SlideChart.dailyChecks,
    SlideChart.defects,
    SlideChart.sections,
    SlideChart.environment,
    SlideChart.products,
    SlideChart.none,
  ];

  /// Builds the deck: Gemini (cloud, through Firebase AI Logic) writes titles,
  /// bullets and narration from the numbers; without a model, or if its reply
  /// is not valid, the same slides are worded from fixed templates.
  static Future<WeeklyDeck> build(
    WeeklyStats stats,
    HybridAi? ai, {
    bool urdu = false,
  }) async {
    final fallback = WeeklyDeck(
      stats: stats,
      slides: urdu ? _templateUr(stats) : _template(stats),
      source: AnswerSource.rules,
      urdu: urdu,
    );
    if (ai == null || stats.isEmpty) return fallback;
    final answer = await ai.generate(
      _prompt(stats, urdu: urdu),
      cloudOnly: true,
    );
    if (answer == null) return fallback;
    final slides = _parse(answer.text, stats, urdu: urdu);
    return slides == null
        ? fallback
        : WeeklyDeck(
            stats: stats,
            slides: slides,
            source: answer.source,
            urdu: urdu,
          );
  }

  static String _prompt(WeeklyStats s, {bool urdu = false}) =>
      '''
You are the QC analyst of a snack factory presenting the weekly packing and
monitoring review to the plant manager. Using ONLY these numbers (do not invent
any other numbers, names or causes), write a 7-slide presentation.
Slides, in this order: 1 kpis (overview), 2 dailyChecks (checks per day),
3 defects (which checks failed, vs last week), 4 sections (pass rate per
section, name the weakest), 5 environment (temperature/humidity readings and
red-limit breaches), 6 products (top products), 7 actions (3 concrete actions
for next week, based only on the numbers).
Return ONLY JSON: {"slides":[{"id":"kpis","title":"...","bullets":["...","..."],"notes":"..."}]}
Titles at most 8 words. 2 to 4 bullets per slide, each at most 14 words.
"notes" is what the presenter says aloud: 2 or 3 friendly sentences.
${urdu ? 'Write every title, bullet and note in Urdu script (اردو), natural factory-floor Urdu, digits as 0-9. Keep the "id" values in English.' : 'Write in English.'}
Numbers: ${jsonEncode(s.toJson())}''';

  static List<DeckSlide>? _parse(
    String text,
    WeeklyStats stats, {
    bool urdu = false,
  }) {
    try {
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      final json =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
      final raw = (json['slides'] as List).cast<Map<String, dynamic>>();
      if (raw.length < 5) return null;
      const ids = [
        'kpis',
        'dailyChecks',
        'defects',
        'sections',
        'environment',
        'products',
        'actions',
      ];
      final templ = urdu ? _templateUr(stats) : _template(stats);
      final out = <DeckSlide>[];
      for (var i = 0; i < ids.length; i++) {
        final m = raw.firstWhere(
          (r) => r['id'] == ids[i],
          orElse: () => i < raw.length ? raw[i] : <String, dynamic>{},
        );
        String clip(Object? v, int n) {
          final t = '${v ?? ''}'.trim();
          return t.length > n ? '${t.substring(0, n - 1)}…' : t;
        }

        final title = clip(m['title'], 70);
        final bullets = [
          for (final b in (m['bullets'] as List? ?? const [])) clip(b, 120),
        ].where((b) => b.isNotEmpty).take(4).toList();
        final notes = clip(m['notes'], 500);
        // Facts stay grounded: if the model wrote any number that the phone
        // did not compute, this slide uses the template wording instead.
        if (!_grounded([title, ...bullets, notes], stats)) {
          out.add(templ[i]);
          continue;
        }
        out.add(
          DeckSlide(
            chart: _order[i],
            title: title.isEmpty ? templ[i].title : title,
            bullets: bullets.isEmpty ? templ[i].bullets : bullets,
            notes: notes.isEmpty ? templ[i].notes : notes,
          ),
        );
      }
      return out;
    } catch (_) {
      return null;
    }
  }

  /// Every number the deck may mention: the computed values, week-over-week
  /// differences, the week's dates and small counts (slide numbers, "3
  /// actions").
  static Set<int> _allowedNumbers(WeeklyStats s) {
    final out = <int>{for (var n = 0; n <= 10; n++) n};
    void walk(Object? v) {
      if (v is num) {
        out.add(v.round());
      } else if (v is Map) {
        v.values.forEach(walk);
      } else if (v is Iterable) {
        v.forEach(walk);
      }
    }

    walk(s.toJson());
    final pr = s.passRate.round();
    if (s.prevPassRate != null) out.add((pr - s.prevPassRate!.round()).abs());
    out.add((s.checks - s.prevChecks).abs());
    for (final d in s.defects.keys) {
      out.add(((s.defects[d] ?? 0) - (s.prevDefects[d] ?? 0)).abs());
    }
    for (var d = 0; d < 7; d++) {
      final day = s.start.add(Duration(days: d));
      out
        ..add(day.day)
        ..add(day.year);
    }
    return out;
  }

  // Integers with optional thousands separators ("1,234") or decimals.
  static final _number = RegExp(r'\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?');

  static bool _grounded(List<String> texts, WeeklyStats s) {
    final allowed = _allowedNumbers(s);
    for (final t in texts) {
      for (final m in _number.allMatches(t)) {
        final v = double.tryParse(m.group(0)!.replaceAll(',', ''));
        // Exact: "67.4" is not the computed 67, and "1,234" is 1234, not 1.
        if (v == null ||
            v != v.roundToDouble() ||
            !allowed.contains(v.toInt())) {
          return false;
        }
      }
    }
    return true;
  }

  static List<DeckSlide> _template(WeeklyStats s) {
    final pr = s.passRate.round();
    final prev = s.prevPassRate?.round();
    final delta = prev == null
        ? ''
        : ' (${pr >= prev ? '+' : ''}${pr - prev} points vs last week)';
    final weak = s.weakestSection == null
        ? null
        : Sections.byId(s.weakestSection!).name;
    final topD = s.topDefect;
    final busiest = s.checksPerDay.indexOf(
      s.checksPerDay.reduce((a, b) => a > b ? a : b),
    );
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return [
      DeckSlide(
        chart: SlideChart.kpis,
        title: 'Week at a glance',
        bullets: [
          '${s.checks} packing checks, $pr% passed every check$delta',
          '${s.readings} temperature/humidity readings, ${s.redReadings} above the red limit',
        ],
        notes:
            'This week the team made ${s.checks} packing checks and $pr percent passed every check. '
            'We logged ${s.readings} temperature and humidity readings, ${s.redReadings} of them above the red limit.',
      ),
      DeckSlide(
        chart: SlideChart.dailyChecks,
        title: 'Checks per day',
        bullets: [
          'Busiest day: ${days[busiest]} with ${s.checksPerDay[busiest].round()} checks',
          'Last week: ${s.prevChecks} checks in total',
        ],
        notes:
            'Checks were highest on ${days[busiest]}. Last week we made ${s.prevChecks} checks in total.',
      ),
      DeckSlide(
        chart: SlideChart.defects,
        title: 'Where checks failed',
        bullets: [
          for (final d in s.defects.entries)
            '${d.key}: ${d.value} (last week ${s.prevDefects[d.key] ?? 0})',
        ],
        notes: topD == null
            ? 'No check failed this week.'
            : '$topD was the most common problem this week with ${s.defects[topD]} failed or warning results.',
      ),
      DeckSlide(
        chart: SlideChart.sections,
        title: 'Pass rate by section',
        bullets: [
          if (weak != null)
            'Weakest section: $weak at ${s.sectionPassRate[s.weakestSection]!.round()}%',
          'Sections with checks: ${s.sectionChecks.values.where((v) => v > 0).length} of ${Sections.all.length}',
        ],
        notes: weak == null
            ? 'No section had checks this week.'
            : '$weak needs the most attention this week.',
      ),
      DeckSlide(
        chart: SlideChart.environment,
        title: 'Temperature and humidity',
        bullets: [
          '${s.readings} readings logged',
          '${s.redReadings} readings above the red limit',
        ],
        notes:
            '${s.redReadings} of ${s.readings} readings crossed the red limit this week.',
      ),
      DeckSlide(
        chart: SlideChart.products,
        title: 'Top products',
        bullets: [
          for (final p in s.topProducts.take(3))
            '${p.$1}: ${p.$2} checks, ${p.$3.round()}% passed',
        ],
        notes: s.topProducts.isEmpty
            ? 'No packing checks this week.'
            : '${s.topProducts.first.$1} was checked most often this week.',
      ),
      DeckSlide(
        chart: SlideChart.none,
        title: 'Actions for next week',
        bullets: [
          if (topD != null) 'Focus line checks on $topD',
          if (weak != null) 'Review $weak with its supervisor',
          if (s.redReadings > 0) 'Check ventilation where readings went red',
          'Keep every scheduled reading on time',
        ],
        notes:
            'For next week, let us focus on the biggest problem areas and keep every reading on time.',
      ),
    ];
  }

  /// Urdu wording of [_template], used offline or if the model reply fails.
  static List<DeckSlide> _templateUr(WeeklyStats s) {
    final pr = s.passRate.round();
    final prev = s.prevPassRate?.round();
    final weak = s.weakestSection == null
        ? null
        : _sectionUr(s.weakestSection!);
    const defectUr = {
      'Weight': 'وزن',
      'Leakage': 'لیکج',
      'Printing': 'پرنٹنگ',
      'Moisture': 'نمی',
    };
    final topD = s.topDefect == null ? null : defectUr[s.topDefect];
    final busiest = s.checksPerDay.indexOf(
      s.checksPerDay.reduce((a, b) => a > b ? a : b),
    );
    const days = ['پیر', 'منگل', 'بدھ', 'جمعرات', 'جمعہ', 'ہفتہ', 'اتوار'];
    return [
      DeckSlide(
        chart: SlideChart.kpis,
        title: 'ہفتے کا خلاصہ',
        bullets: [
          '${s.checks} پیکنگ چیکس، $pr فیصد تمام چیکس میں پاس${prev == null ? '' : ' (پچھلا ہفتہ $prev فیصد)'}',
          '${s.readings} درجہ حرارت/نمی ریڈنگز، ${s.redReadings} سرخ حد سے اوپر',
        ],
        notes:
            'اس ہفتے ٹیم نے ${s.checks} پیکنگ چیکس کیے اور $pr فیصد تمام چیکس میں پاس ہوئے۔ '
            '${s.readings} ریڈنگز میں سے ${s.redReadings} سرخ حد سے اوپر تھیں۔',
      ),
      DeckSlide(
        chart: SlideChart.dailyChecks,
        title: 'روزانہ چیکس',
        bullets: [
          'سب سے زیادہ: ${days[busiest]} کو ${s.checksPerDay[busiest].round()} چیکس',
          'پچھلے ہفتے کل ${s.prevChecks} چیکس',
        ],
        notes:
            'سب سے زیادہ چیکس ${days[busiest]} کو ہوئے۔ پچھلے ہفتے کل ${s.prevChecks} چیکس ہوئے تھے۔',
      ),
      DeckSlide(
        chart: SlideChart.defects,
        title: 'کون سے چیکس فیل ہوئے',
        bullets: [
          for (final d in s.defects.entries)
            '${defectUr[d.key]}: ${d.value} (پچھلا ہفتہ ${s.prevDefects[d.key] ?? 0})',
        ],
        notes: topD == null
            ? 'اس ہفتے کوئی چیک فیل نہیں ہوا۔'
            : 'اس ہفتے سب سے بڑا مسئلہ $topD رہا۔',
      ),
      DeckSlide(
        chart: SlideChart.sections,
        title: 'سیکشن کے لحاظ سے پاس ریٹ',
        bullets: [
          if (weak != null)
            'سب سے کمزور سیکشن: $weak، ${s.sectionPassRate[s.weakestSection]!.round()} فیصد',
        ],
        notes: weak == null
            ? 'اس ہفتے کسی سیکشن میں چیکس نہیں ہوئے۔'
            : 'اس ہفتے $weak پر سب سے زیادہ توجہ چاہیے۔',
      ),
      DeckSlide(
        chart: SlideChart.environment,
        title: 'درجہ حرارت اور نمی',
        bullets: ['${s.readings} ریڈنگز', '${s.redReadings} سرخ حد سے اوپر'],
        notes:
            '${s.readings} میں سے ${s.redReadings} ریڈنگز سرخ حد سے اوپر گئیں۔',
      ),
      DeckSlide(
        chart: SlideChart.products,
        title: 'اہم پروڈکٹس',
        bullets: [
          for (final p in s.topProducts.take(3))
            '${p.$1}: ${p.$2} چیکس، ${p.$3.round()} فیصد پاس',
        ],
        notes: s.topProducts.isEmpty
            ? 'اس ہفتے کوئی پیکنگ چیک نہیں ہوا۔'
            : 'سب سے زیادہ ${s.topProducts.first.$1} کو چیک کیا گیا۔',
      ),
      DeckSlide(
        chart: SlideChart.none,
        title: 'اگلے ہفتے کے اقدامات',
        bullets: [
          if (topD != null) '$topD کے چیکس پر خاص توجہ',
          if (weak != null) '$weak کا سپروائزر کے ساتھ جائزہ',
          if (s.redReadings > 0)
            'جہاں ریڈنگ سرخ ہوئی وہاں ہوا کا نظام چیک کریں',
          'ہر ریڈنگ وقت پر درج کریں',
        ],
        notes: 'اگلے ہفتے بڑے مسائل پر توجہ دیں اور ہر ریڈنگ وقت پر درج کریں۔',
      ),
    ];
  }

  static String _sectionUr(String id) =>
      const {
        'chips': 'چپس',
        'peri_peri': 'پیری پیری',
        'nimko': 'نمکو',
        'wafer': 'ویفر',
        'chocolate': 'چاکلیٹ',
      }[id] ??
      id;
}

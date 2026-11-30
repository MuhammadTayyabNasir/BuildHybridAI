import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../assistant/assistant_intent.dart';
import '../../assistant/hybrid_ai_factory.dart';
import '../../assistant/voice_io.dart';
import '../../core/constants/sections.dart';
import '../../presentation/pptx_export.dart';
import '../../presentation/save_file.dart'
    if (dart.library.js_interop) '../../presentation/save_file_web.dart';
import '../../presentation/weekly_report.dart';
import '../../services/local_storage_service.dart';
import '../../services/th_threshold_service.dart';
import '../../ui/dabba_mascot.dart';
import '../../ui/pma_ui.dart';
import '../extraction/extraction_screen.dart';

/// Weekly review as a presentation: pick a week, Gemini (Firebase AI Logic,
/// cloud) writes the slides from the week's numbers, the app draws the
/// charts, Dabba presents it aloud, and it exports as a PowerPoint file.
class WeeklyPresentationScreen extends StatefulWidget {
  const WeeklyPresentationScreen({super.key});

  @override
  State<WeeklyPresentationScreen> createState() =>
      _WeeklyPresentationScreenState();
}

class _WeeklyPresentationScreenState extends State<WeeklyPresentationScreen> {
  late DateTime _week = weekStart(DateTime.now());
  WeeklyDeck? _deck;
  bool _building = false;
  bool _presenting = false;
  bool _exporting = false;
  bool _speaking = false;
  bool _urdu = false;
  int _page = 0;
  final _pages = PageController();
  final _voice = VoiceIo();
  final _keys = <GlobalKey>[];
  final _exportKey = GlobalKey();

  /// Where the share sheet points from (required on iPad).
  Rect? get _exportRect {
    final box = _exportKey.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  void dispose() {
    _presenting = false;
    _voice.stopSpeaking();
    _voice.dispose();
    _pages.dispose();
    super.dispose();
  }

  List<DateTime> get _weeks => [
    for (var i = 0; i < 8; i++)
      weekStart(DateTime.now()).subtract(Duration(days: 7 * i)),
  ];

  String _weekLabel(DateTime w, int i) {
    if (i == 0) return 'This week';
    if (i == 1) return 'Last week';
    final e = w.add(const Duration(days: 6));
    return '${w.day}–${e.day} ${WeeklyStats.label3(e.month)}';
  }

  Future<void> _build() async {
    final local = context.read<LocalStorageService>();
    final thresholds = context.read<ThThresholdService>();
    await _stop();
    if (!mounted) return;
    setState(() {
      _building = true;
      _deck = null;
    });
    final stats = WeeklyStats.compute(
      start: _week,
      entries: local.getEntries(),
      reports: local.getTempHumidityReports(),
      threshold: thresholds.forSection,
    );
    final deck = await WeeklyDeck.build(stats, createHybridAi(), urdu: _urdu);
    if (!mounted) return;
    _keys
      ..clear()
      ..addAll(List.generate(deck.slides.length, (_) => GlobalKey()));
    setState(() {
      _deck = deck;
      _building = false;
      _page = 0;
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  Future<void> _stop() async {
    _presenting = false;
    await _voice.stopSpeaking();
    if (mounted) setState(() => _speaking = false);
  }

  /// Dabba reads each slide's notes, then moves to the next slide.
  Future<void> _present() async {
    final deck = _deck;
    if (deck == null) return;
    if (_presenting) return _stop();
    setState(() => _presenting = true);
    for (var i = _page; i < deck.slides.length && _presenting && mounted; i++) {
      if (i != _page) {
        await _pages.animateToPage(
          i,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        );
      }
      setState(() => _speaking = true);
      final spoke = await _voice.say(deck.slides[i].notes, urdu: deck.urdu);
      if (!spoke) await Future<void>.delayed(const Duration(seconds: 4));
      if (!mounted) return;
      setState(() => _speaking = false);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (mounted) setState(() => _presenting = false);
  }

  Future<void> _export() async {
    final deck = _deck;
    if (deck == null) return;
    await _stop();
    setState(() => _exporting = true);
    try {
      final pngs = <Uint8List>[];
      for (var i = 0; i < deck.slides.length; i++) {
        // Only the visible page is painted, so step through every slide.
        _pages.jumpToPage(i);
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(const Duration(milliseconds: 120));
        final boundary =
            _keys[i].currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary == null) throw StateError('slide ${i + 1} not drawn');
        final image = await boundary.toImage(pixelRatio: 2); // 1920 × 1080
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        pngs.add(data!.buffer.asUint8List());
      }
      final bytes = PptxExport.build(
        title: 'PMA weekly review ${deck.stats.label}',
        slidePngs: pngs,
        notes: [for (final s in deck.slides) s.notes],
      );
      final name =
          'PMA-weekly-${deck.stats.start.year}-${deck.stats.start.month}-${deck.stats.start.day}.pptx';
      if (kIsWeb) {
        await downloadFile(bytes, name, _pptxMime);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Downloaded $name')));
        }
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$name');
        await file.writeAsBytes(bytes);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: _pptxMime)],
            text: 'PMA weekly review ${deck.stats.label}',
            sharePositionOrigin: _exportRect,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
      if (_pages.hasClients) _pages.jumpToPage(_page);
    }
  }

  static const _pptxMime =
      'application/vnd.openxmlformats-officedocument.presentationml.presentation';

  @override
  Widget build(BuildContext context) {
    final deck = _deck;
    return Scaffold(
      backgroundColor: Pma.canvas,
      appBar: const PmaAppBar(title: Text('Weekly presentation')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          GradientHero(
            bottomRadius: 28,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Pick a week. Gemini writes the review from your numbers, the app draws the charts, '
                          'and Dabba presents it. Export it as PowerPoint.',
                          style: TextStyle(color: Colors.white, height: 1.35),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Dabba(
                        mood: _speaking
                            ? DabbaMood.speaking
                            : (_building
                                  ? DabbaMood.thinking
                                  : DabbaMood.happy),
                        size: 64,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (i, w) in _weeks.indexed)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(_weekLabel(w, i)),
                              selected: w == _week,
                              onSelected: (_) => setState(() {
                                _week = w;
                                _deck = null;
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text(
                        'Language',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 10),
                      for (final (label, ur) in const [
                        ('English', false),
                        ('اردو', true),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: _urdu == ur,
                            onSelected: (_) => setState(() {
                              _urdu = ur;
                              _deck = null;
                            }),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Pma.ink,
                            shape: const StadiumBorder(),
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _building ? null : _build,
                          icon: _building
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome),
                          label: Text(
                            _building ? 'Building…' : 'Build presentation',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Add data from a file (photo or PDF)',
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ExtractionScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.upload_file),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (deck == null && !_building)
            const PmaEmpty(
              image: 'tile_insights',
              title: 'No presentation yet',
              message:
                  'Choose a week and tap "Build presentation". To add old paper sheets first, tap the upload '
                  'button: AI reads the photo or PDF and you review the rows before they are saved.',
            ),
          if (_building)
            const PmaEmpty(
              image: 'tile_insights',
              title: 'Gemini is writing the slides…',
              message:
                  'Numbers are computed on the phone; only counts and averages are sent.',
            ),
          if (deck != null) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      deck.stats.isEmpty
                          ? 'No data in this week'
                          : deck.stats.label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Pma.ink,
                      ),
                    ),
                  ),
                  _SourcePill(deck.source),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: ConstrainedBox(
                // Readable on desktop: the slide does not grow past ~820 px.
                constraints: const BoxConstraints(maxWidth: 820),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: deck.slides.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: FittedBox(
                          child: RepaintBoundary(
                            key: _keys[i],
                            child: _Slide(deck: deck, index: i),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous slide',
                  onPressed: _page == 0
                      ? null
                      : () => _pages.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        ),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(
                  '${_page + 1} / ${deck.slides.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'Next slide',
                  onPressed: _page >= deck.slides.length - 1
                      ? null
                      : () => _pages.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        ),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: PmaCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.record_voice_over_rounded,
                      color: Pma.ember,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        deck.slides[_page].notes,
                        textDirection: deck.urdu
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        style: const TextStyle(color: Pma.ink, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Pma.ember,
                        shape: const StadiumBorder(),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _exporting ? null : _present,
                      icon: Icon(
                        _presenting
                            ? Icons.stop_rounded
                            : Icons.slideshow_rounded,
                      ),
                      label: Text(_presenting ? 'Stop' : 'Present'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: _exportKey,
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _exporting ? null : _export,
                      icon: _exporting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded),
                      label: const Text('Export'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SourcePill extends StatelessWidget {
  const _SourcePill(this.source);
  final AnswerSource source;

  @override
  Widget build(BuildContext context) => TrendPill(
    label: switch (source) {
      AnswerSource.cloud => 'Written by cloud Gemini',
      AnswerSource.onDevice => 'Written on-device',
      AnswerSource.rules => 'Template (no AI)',
    },
    color: source == AnswerSource.rules ? Pma.inkSoft : Pma.ember,
  );
}

/// One slide, designed at 960 × 540 and scaled to fit, so the screen and the
/// exported PowerPoint look the same.
class _Slide extends StatelessWidget {
  const _Slide({required this.deck, required this.index});
  final WeeklyDeck deck;
  final int index;

  @override
  Widget build(BuildContext context) {
    final s = deck.slides[index];
    final st = deck.stats;
    final dir = deck.urdu ? TextDirection.rtl : TextDirection.ltr;
    return SizedBox(
      width: 960,
      height: 540,
      child: Material(
        color: const Color(0xFFFFFBF8),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 14,
              child: Container(
                decoration: const BoxDecoration(gradient: Pma.heroGradient),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(54, 36, 44, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    deck.urdu
                        ? 'ہفتہ وار جائزہ · ${st.label}'
                        : 'WEEKLY REVIEW · ${st.label.toUpperCase()}',
                    style: const TextStyle(
                      color: Pma.ember,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.title,
                    textDirection: dir,
                    style: TextStyle(
                      color: Pma.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: deck.urdu ? 34 : 38,
                      height: deck.urdu ? 1.5 : 1.1,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Expanded(
                    // Urdu mirrors the slide: bullets right, chart left.
                    child: Directionality(
                      textDirection: dir,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final b in s.bullets)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          margin: const EdgeInsets.only(
                                            top: 10,
                                            right: 12,
                                          ),
                                          width: 10,
                                          height: 10,
                                          decoration: const BoxDecoration(
                                            color: Pma.flame,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            b,
                                            textDirection: dir,
                                            style: TextStyle(
                                              fontSize: deck.urdu ? 20 : 21,
                                              color: Pma.ink,
                                              height: deck.urdu ? 1.6 : 1.3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 28),
                          Expanded(
                            flex: 6,
                            // Charts keep left-to-right numbers and labels.
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: _SlideChart(chart: s.chart, stats: st),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Image.asset(
                        'assets/images/pma_mark.png',
                        width: 26,
                        height: 26,
                        errorBuilder: (_, _, _) => const SizedBox(),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'PMA · Packing & Monitoring',
                        style: TextStyle(color: Pma.inkSoft, fontSize: 13),
                      ),
                      const Spacer(),
                      Text(
                        '${index + 1} / ${deck.slides.length}',
                        style: const TextStyle(
                          color: Pma.inkSoft,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideChart extends StatelessWidget {
  const _SlideChart({required this.chart, required this.stats});
  final SlideChart chart;
  final WeeklyStats stats;

  static const _days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final st = stats;
    switch (chart) {
      case SlideChart.kpis:
        // 2 × 2 grid of KPI cards.
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Kpi(
              'Packing checks',
              '${st.checks}',
              sub: 'last week ${st.prevChecks}',
            ),
            _Kpi(
              'Passed all checks',
              '${st.passRate.round()}%',
              sub: st.prevPassRate == null
                  ? null
                  : 'last week ${st.prevPassRate!.round()}%',
              color: st.passRate >= 80
                  ? Pma.good
                  : (st.passRate >= 60 ? Pma.warn : Pma.bad),
            ),
            _Kpi('T/H readings', '${st.readings}'),
            _Kpi(
              'Above red limit',
              '${st.redReadings}',
              color: st.redReadings == 0 ? Pma.good : Pma.bad,
            ),
          ],
        );
      case SlideChart.dailyChecks:
        return _Card(
          child: RoundedBarChart(
            values: st.checksPerDay,
            labels: _days,
            unit: ' checks',
            height: 300,
          ),
        );
      case SlideChart.defects:
        final max = [
          ...st.defects.values,
          ...st.prevDefects.values,
          1,
        ].reduce((a, b) => a > b ? a : b);
        return _Card(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final d in st.defects.entries)
                _Bar(
                  d.key,
                  d.value / max,
                  '${d.value}',
                  Pma.bad,
                  ghost: (st.prevDefects[d.key] ?? 0) / max,
                ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  _Legend(Pma.bad, 'This week'),
                  SizedBox(width: 16),
                  _Legend(Color(0xFFF1E6E1), 'Last week'),
                ],
              ),
            ],
          ),
        );
      case SlideChart.sections:
        return _Card(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final sec in Sections.all)
                if ((st.sectionChecks[sec.id] ?? 0) > 0)
                  _Bar(
                    sec.name,
                    st.sectionPassRate[sec.id]! / 100,
                    '${st.sectionPassRate[sec.id]!.round()}%',
                    st.sectionPassRate[sec.id]! >= 80
                        ? Pma.good
                        : (st.sectionPassRate[sec.id]! >= 60
                              ? Pma.warn
                              : Pma.bad),
                  ),
            ],
          ),
        );
      case SlideChart.environment:
        return _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Expanded(
                    child: Text(
                      'Section',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 90,
                    child: Text(
                      'Avg °C',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 90,
                    child: Text(
                      'Avg %RH',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(),
              for (final sec in Sections.all)
                if (st.sectionAvgTemp.containsKey(sec.id) ||
                    st.sectionAvgHum.containsKey(sec.id))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            sec.name,
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: Text(
                            st.sectionAvgTemp[sec.id]?.toStringAsFixed(1) ??
                                '—',
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: Text(
                            st.sectionAvgHum[sec.id]?.toStringAsFixed(1) ?? '—',
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        );
      case SlideChart.products:
        return _Card(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final p in st.topProducts)
                _Bar(
                  p.$1,
                  p.$3 / 100,
                  '${p.$3.round()}% · ${p.$2}',
                  p.$3 >= 80 ? Pma.good : (p.$3 >= 60 ? Pma.warn : Pma.bad),
                ),
            ],
          ),
        );
      case SlideChart.none:
        return const Center(child: Pma3d('all_done', size: 300, float: false));
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: Pma.softShadow,
    ),
    child: child,
  );
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, {this.sub, this.color = Pma.ink});
  final String label;
  final String value;
  final String? sub;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 212,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: Pma.softShadow,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Pma.inkSoft, fontSize: 15),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 34,
            fontWeight: FontWeight.w800,
            height: 1.1,
          ),
        ),
        if (sub != null)
          Text(sub!, style: const TextStyle(color: Pma.inkSoft, fontSize: 14)),
      ],
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.fraction, this.value, this.color, {this.ghost});
  final String label;
  final double fraction;
  final String value;
  final Color color;
  final double? ghost;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, color: Pma.ink),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) => Stack(
              children: [
                Container(
                  height: 26,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F0EC),
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                if (ghost != null)
                  Container(
                    height: 26,
                    width: c.maxWidth * ghost!.clamp(0.0, 1.0),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1E6E1),
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                Container(
                  height: 26,
                  width: c.maxWidth * fraction.clamp(0.0, 1.0),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 100,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 14, color: Pma.inkSoft)),
    ],
  );
}

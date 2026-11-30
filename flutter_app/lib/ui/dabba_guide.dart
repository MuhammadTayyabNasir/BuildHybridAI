import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../assistant/voice_io.dart';
import '../screens/analytics/advanced_analytics_screen.dart';
import '../screens/analytics/week_analysis_screen.dart';
import '../screens/automations/automations_screen.dart';
import '../screens/extraction/extraction_screen.dart';
import '../screens/presentation/weekly_presentation_screen.dart';
import '../screens/sections/section_home_screen.dart';
import '../screens/sections/temp_humidity/temp_humidity_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../services/local_storage_service.dart';
import 'dabba_mascot.dart';
import 'pma_ui.dart';

/// App-wide navigation state, so Dabba can switch tabs during the tour and
/// know which page is on screen.
class PmaNav {
  PmaNav._();

  /// Selected HomeShell tab (0 Today, 1 Assistant, 2 Insights, 3 Sections).
  static final tab = ValueNotifier<int>(0);

  /// Widget type of the top pushed screen (e.g. "SettingsScreen"), or null
  /// when a HomeShell tab is showing.
  static final route = ValueNotifier<String?>(null);

  /// Number of dialogs, sheets and menus open; Dabba hides while any is.
  static final popups = ValueNotifier<int>(0);

  static final navigatorKey = GlobalKey<NavigatorState>();
  static final observer = _PmaRouteObserver();

  /// Desktop only: pages open inside the content area (next to the sidebar)
  /// through this nested navigator.
  static final contentKey = GlobalKey<NavigatorState>();
  static final contentObserver = _PmaRouteObserver();

  /// Opens Dabba's explanation of the current page (set by DabbaGuide).
  static VoidCallback? explain;

  /// Back to the tab's first page in both navigators.
  static void popToTabs() {
    contentKey.currentState?.popUntil((r) => r.isFirst);
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
  }

  static String? _top(_PmaRouteObserver o) {
    for (final n in o._stack.reversed) {
      if (n != null) return n;
    }
    return null;
  }

  /// The page on screen: a page in the desktop content area wins, then a
  /// page on the root navigator (phones).
  static void _recompute() => WidgetsBinding.instance.addPostFrameCallback(
    (_) => route.value = _top(contentObserver) ?? _top(observer),
  );
}

class _PmaRouteObserver extends NavigatorObserver {
  final _stack = <String?>[];

  String? _name(Route<dynamic> r) {
    if (r.isFirst || r is! MaterialPageRoute) return null;
    final ctx = navigator?.context;
    if (ctx == null) return null;
    try {
      // Builders only construct the page widget. Type checks (not
      // runtimeType names) so this also works in minified web builds.
      final w = r.builder(ctx);
      return switch (w) {
        SectionHomeScreen() => 'SectionHomeScreen',
        TempHumidityScreen() => 'TempHumidityScreen',
        SettingsScreen() => 'SettingsScreen',
        AutomationsScreen() => 'AutomationsScreen',
        ExtractionScreen() => 'ExtractionScreen',
        AdvancedAnalyticsScreen() => 'AdvancedAnalyticsScreen',
        WeekAnalysisScreen() => 'WeekAnalysisScreen',
        WeeklyPresentationScreen() => 'WeeklyPresentationScreen',
        _ => '',
      };
    } catch (_) {
      return null;
    }
  }

  // Page routes are counted; dialogs and menus (null) keep the page below.
  void _publish() => PmaNav._recompute();

  void _popup(Route<dynamic>? route, int delta) {
    if (route is PageRoute || route == null) return;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => PmaNav.popups.value = math.max(0, PmaNav.popups.value + delta),
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(_entry(route));
    _popup(route, 1);
    _publish();
  }

  /// '' marks a page with no description; null marks the home route, dialogs
  /// and menus, which leave the page below in charge.
  String? _entry(Route<dynamic>? route) =>
      route is PageRoute && !route.isFirst ? (_name(route) ?? '') : null;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_stack.isNotEmpty) _stack.removeLast();
    _popup(route, -1);
    _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_stack.isNotEmpty) _stack.removeLast();
    _popup(route, -1);
    _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (_stack.isNotEmpty) _stack.removeLast();
    _stack.add(_entry(newRoute));
    _publish();
  }
}

/// What Dabba says about each page: English and Urdu.
class DabbaPages {
  DabbaPages._();

  static const tabs = ['today', 'assistant', 'insights', 'sections'];

  static const Map<String, (String, String, String)> _pages = {
    'today': (
      'Today',
      'This is Today. The belt shows how the shift is going: readings and packing checks so far, what is still missing, and each section\'s latest temperature and humidity.',
      'یہ آج کا صفحہ ہے۔ یہاں شفٹ کی ریڈنگز، پیکنگ چیکس، باقی رہ جانے والی ریڈنگز اور ہر سیکشن کا تازہ درجہ حرارت اور نمی نظر آتی ہے۔',
    ),
    'assistant': (
      'Assistant',
      'Talk to me here in Urdu, Roman Urdu or English. Say "Peri Peri humidity 45" and I read it back before saving. Live mode lets us chat naturally when you are online.',
      'یہاں مجھ سے اردو یا انگریزی میں بات کریں۔ "پیری پیری ہیومیڈیٹی 45" بولیں، میں سنا کر تصدیق کے بعد محفوظ کروں گا۔',
    ),
    'insights': (
      'Insights',
      'Insights builds a dashboard with Gemini from your numbers, with no names sent, and I can read the explanation aloud.',
      'یہاں جیمنائی آپ کے اعداد سے ڈیش بورڈ بناتا ہے، نام نہیں بھیجے جاتے، اور میں وضاحت پڑھ کر سنا سکتا ہوں۔',
    ),
    'sections': (
      'Sections',
      'Every production section lives here: packing sheets, temperature logs and analytics. Admins also manage products, machines and users from the menu.',
      'یہاں ہر سیکشن کی پیکنگ شیٹس، درجہ حرارت کے ریکارڈ اور تجزیہ موجود ہے۔',
    ),
    'SectionHomeScreen': (
      'Section',
      'This section\'s packing sheets and checks. Add an entry with the button, or tap a row to see weight, leakage, printing and moisture results.',
      'اس سیکشن کی پیکنگ شیٹس۔ نئی انٹری بٹن سے کریں یا کسی قطار پر ٹیپ کر کے نتائج دیکھیں۔',
    ),
    'TempHumidityScreen': (
      'Temperature & humidity',
      'Temperature and humidity readings for this section, coloured green, yellow or red against the admin limits.',
      'اس سیکشن کی درجہ حرارت اور نمی کی ریڈنگز، حد کے مطابق سبز، پیلا یا سرخ۔',
    ),
    'SettingsScreen': (
      'Settings',
      'Settings: fast mode, the reading schedule, how entries are typed, and for admins, sample data and limits.',
      'سیٹنگز: فاسٹ موڈ، ریڈنگ کا شیڈول، انٹری کا طریقہ، اور ایڈمن کے لیے نمونہ ڈیٹا۔',
    ),
    'AutomationsScreen': (
      'Automations',
      'Automations run on the phone, even offline: shift-end missed-reading checks, red-limit alerts and reminders. I can suggest rules, but an admin approves them.',
      'خودکار اصول فون پر چلتے ہیں، آف لائن بھی: شفٹ کے آخر میں چیک، سرخ حد کے الرٹ اور یاد دہانیاں۔',
    ),
    'ExtractionScreen': (
      'Paper forms',
      'Photograph an old paper sheet or upload a scanned PDF. Ditto marks are filled in, and you review every row before it is saved.',
      'پرانی کاغذی شیٹ کی تصویر لیں یا اسکین پی ڈی ایف دیں۔ ہر قطار محفوظ کرنے سے پہلے دیکھیں۔',
    ),
    'AdvancedAnalyticsScreen': (
      'Analytics',
      'Analytics compares sections, pass rates and the most common defects for the dates you pick.',
      'یہاں سیکشنز، پاس ریٹ اور عام خرابیوں کا موازنہ ہے۔',
    ),
    'WeeklyPresentationScreen': (
      'Weekly presentation',
      'Pick a week and I build a presentation from your numbers with Gemini, with charts. Tap Present and I talk you through it, or export it as PowerPoint. Upload old paper sheets first with the upload button.',
      'ہفتہ چنیں، میں جیمنائی سے آپ کے اعداد پر چارٹس والی پریزنٹیشن بناؤں گا اور سنا کر بتاؤں گا۔ اسے پاورپوائنٹ میں بھی نکال سکتے ہیں۔',
    ),
    'WeekAnalysisScreen': (
      'Week analysis',
      'Week analysis finds the weakest link: which check got worse week over week, per section.',
      'ہفتہ وار تجزیہ بتاتا ہے کہ کون سا چیک پچھلے ہفتے سے خراب ہوا۔',
    ),
  };

  static (String, String, String) of(String? key) =>
      _pages[key] ??
      (
        'This page',
        'Tap any card or button to open it. Call me anytime by tapping me, or go to the Assistant tab to talk.',
        'کسی بھی کارڈ یا بٹن پر ٹیپ کریں۔ مجھے کبھی بھی ٹیپ کر کے بلائیں۔',
      );
}

/// Dabba floating over the app: hovers in the corner, explains the current
/// page when tapped, and gives a skippable tour of every tab on first start.
/// Placed in MaterialApp.builder, above every route.
class DabbaGuide extends StatefulWidget {
  const DabbaGuide({super.key});

  static const _tourKey = 'pma_dabba_tour_done';

  @override
  State<DabbaGuide> createState() => _DabbaGuideState();
}

class _DabbaGuideState extends State<DabbaGuide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hover = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hover only when the system allows motion.
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _hover.stop();
    } else if (!_hover.isAnimating) {
      _hover.repeat();
    }
  }

  final _voice = VoiceIo();

  bool _open = false;
  bool _hidden = false;
  bool _muted = false;
  bool _speaking = false;
  int? _tourStep;

  @override
  void initState() {
    super.initState();
    PmaNav.tab.addListener(_onNav);
    PmaNav.route.addListener(_onNav);
    PmaNav.popups.addListener(_onNav);
    PmaNav.explain = _toggle;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      final local = context.read<LocalStorageService>();
      if (local.getMeta(DabbaGuide._tourKey) != '1') _startTour();
    });
  }

  @override
  void dispose() {
    PmaNav.tab.removeListener(_onNav);
    PmaNav.route.removeListener(_onNav);
    PmaNav.popups.removeListener(_onNav);
    if (PmaNav.explain == _toggle) PmaNav.explain = null;
    _hover.dispose();
    _speakingNow.dispose();
    _voice.dispose();
    super.dispose();
  }

  void _onNav() {
    if (!mounted) return;
    // During the tour, picking a tab by hand jumps the tour to that tab.
    final step = _tourStep;
    if (step != null &&
        PmaNav.route.value == null &&
        PmaNav.tab.value != step) {
      setState(() => _tourStep = PmaNav.tab.value);
      _voice.stopSpeaking();
      _say(DabbaPages.of(DabbaPages.tabs[PmaNav.tab.value.clamp(0, 3)]).$2);
      return;
    }
    // Outside the tour, a new page closes the old explanation.
    if (_tourStep == null && _open) {
      _voice.stopSpeaking();
      _open = false;
    }
    setState(() {});
  }

  String? get _pageKey =>
      PmaNav.route.value ?? DabbaPages.tabs[PmaNav.tab.value.clamp(0, 3)];

  /// Mirrors [_speaking] for the explanation sheet, which lives in its own
  /// route and cannot read this state directly.
  final _speakingNow = ValueNotifier<bool>(false);

  Future<void> _say(String text) async {
    if (_muted) return;
    setState(() => _speaking = true);
    _speakingNow.value = true;
    await _voice.say(text, urdu: false);
    _speakingNow.value = false;
    if (mounted) setState(() => _speaking = false);
  }

  void _startTour() {
    PmaNav.popToTabs();
    setState(() {
      _hidden = false;
      _tourStep = 0;
      _open = true;
    });
    _showStep();
  }

  void _showStep() {
    final step = _tourStep;
    if (step == null) return;
    if (PmaNav.tab.value != step) {
      PmaNav.tab.value = step; // _onNav sees tab == step and does nothing
    }
    final page = DabbaPages.of(DabbaPages.tabs[step]);
    _voice.stopSpeaking();
    _say(step == 0 ? "Hi, I'm Dabba! ${page.$2}" : page.$2);
  }

  Future<void> _endTour() async {
    await _voice.stopSpeaking();
    if (!mounted) return;
    await context.read<LocalStorageService>().setMeta(DabbaGuide._tourKey, '1');
    PmaNav.tab.value = 0;
    setState(() {
      _tourStep = null;
      _open = false;
      _speaking = false;
    });
  }

  void _next() {
    final step = _tourStep;
    if (step == null) return;
    if (step >= DabbaPages.tabs.length - 1) {
      _endTour();
      return;
    }
    setState(() => _tourStep = step + 1);
    _showStep();
  }

  /// Tapping Dabba opens a bottom sheet that explains the current page.
  /// It is a normal route, so Back closes it, it scrolls on small phones and
  /// it never stays over the page's own buttons.
  Future<void> _toggle() async {
    if (_tourStep != null) return;
    final ctx = PmaNav.navigatorKey.currentContext;
    if (ctx == null) return;
    final page = DabbaPages.of(_pageKey);
    _say(page.$2);
    Widget sheet(BuildContext sheetCtx) => _ExplainSheet(
      title: page.$1,
      en: page.$2,
      ur: page.$3,
      speaking: _speakingNow,
      onListen: () {
        _voice.stopSpeaking();
        _say(page.$2);
      },
      onTalk: () {
        Navigator.pop(sheetCtx);
        _talk();
      },
      onTour: () {
        Navigator.pop(sheetCtx);
        _startTour();
      },
      onHide: () {
        Navigator.pop(sheetCtx);
        setState(() => _hidden = true);
      },
    );
    if (MediaQuery.sizeOf(ctx).width >= pmaWideBreakpoint) {
      // Desktop: a supporting side panel slides in from the right.
      await showGeneralDialog<void>(
        context: ctx,
        barrierDismissible: true,
        barrierLabel: 'Close Dabba',
        barrierColor: Colors.black.withValues(alpha: 0.18),
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (panelCtx, _, _) => Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.white,
            elevation: 16,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 420,
              height: double.infinity,
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(panelCtx),
                      ),
                    ),
                  ),
                  Expanded(child: sheet(panelCtx)),
                ],
              ),
            ),
          ),
        ),
        transitionBuilder: (_, anim, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: ctx,
        showDragHandle: true,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        builder: sheet,
      );
    }
    await _voice.stopSpeaking();
    _speakingNow.value = false;
    if (mounted) setState(() => _speaking = false);
  }

  void _talk() {
    _voice.stopSpeaking();
    PmaNav.popToTabs();
    PmaNav.tab.value = 1;
    setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final wide = mq.size.width >= pmaWideBreakpoint;
    // Screens that already show their own Dabba.
    final onAssistant =
        (PmaNav.route.value == null && PmaNav.tab.value == 1) ||
        PmaNav.route.value == 'WeeklyPresentationScreen';
    final keyboard = mq.viewInsets.bottom > 0;
    // The Assistant tab has its own Dabba; stay out of the way there and
    // while typing, except during the tour.
    // Desktop: the sidebar's "Ask Dabba" card replaces the floating Dabba,
    // which would collide with alert cards in the corner.
    if (_hidden ||
        (_tourStep == null &&
            (wide || onAssistant || keyboard || PmaNav.popups.value > 0))) {
      return const SizedBox.shrink();
    }
    // Clear of the floating pill bar (68 + 12 margin) with room for the hover.
    final bottom =
        mq.padding.bottom +
        (wide ? 24.0 : (PmaNav.route.value == null ? 104.0 : 20.0));
    final page = _tourStep != null
        ? DabbaPages.of(DabbaPages.tabs[_tourStep!])
        : DabbaPages.of(_pageKey);
    final mood = _speaking
        ? DabbaMood.speaking
        : _open
        ? DabbaMood.happy
        : DabbaMood.idle;

    return Stack(
      children: [
        if (_open)
          Positioned(
            right: 16,
            left: wide ? null : 16,
            bottom: bottom + 78,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: _Bubble(
                title: page.$1,
                en: page.$2,
                ur: page.$3,
                tourStep: _tourStep,
                tourTotal: DabbaPages.tabs.length,
                muted: _muted,
                onMute: () {
                  _voice.stopSpeaking();
                  setState(() {
                    _muted = !_muted;
                    _speaking = false;
                  });
                },
                onNext: _next,
                onSkip: _endTour,
                onClose: _toggle,
                onListen: () => _say(page.$2),
                onTour: () {
                  setState(() => _open = false);
                  _startTour();
                },
                onTalk: _talk,
                onHide: () {
                  _voice.stopSpeaking();
                  setState(() {
                    _hidden = true;
                    _open = false;
                  });
                },
              ),
            ),
          ),
        AnimatedBuilder(
          animation: _hover,
          builder: (context, child) {
            final t = _hover.value * 2 * math.pi;
            final dx = 14 + 10 * math.sin(t);
            // A slow figure-eight hover. On inner phone pages Dabba moves to
            // the bottom-left so it never covers their action buttons.
            final left = !wide && PmaNav.route.value != null;
            return Positioned(
              right: left ? null : dx,
              left: left ? dx : null,
              bottom: bottom + 6 * math.sin(2 * t),
              child: child!,
            );
          },
          child: Semantics(
            button: true,
            label: 'Dabba, tap to explain this page',
            child: GestureDetector(
              onTap: _toggle,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Dabba(mood: mood, size: 64),
                  if (!_open)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: Pma.ember,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.question_mark_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The page explanation shown when Dabba is tapped.
class _ExplainSheet extends StatelessWidget {
  const _ExplainSheet({
    required this.title,
    required this.en,
    required this.ur,
    required this.speaking,
    required this.onListen,
    required this.onTalk,
    required this.onTour,
    required this.onHide,
  });

  final String title;
  final String en;
  final String ur;
  final ValueListenable<bool> speaking;
  final VoidCallback onListen, onTalk, onTour, onHide;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: speaking,
                builder: (_, talking, _) => Dabba(
                  mood: talking ? DabbaMood.speaking : DabbaMood.happy,
                  size: 72,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dabba explains',
                      style: TextStyle(color: Pma.inkSoft, fontSize: 12.5),
                    ),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Pma.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            en,
            style: const TextStyle(color: Pma.ink, height: 1.4, fontSize: 15),
          ),
          const SizedBox(height: 10),
          Text(
            ur,
            textDirection: TextDirection.rtl,
            style: const TextStyle(
              color: Pma.inkSoft,
              height: 1.6,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Pma.ink,
                  shape: const StadiumBorder(),
                ),
                onPressed: onTalk,
                icon: const Icon(Icons.mic_rounded, size: 18),
                label: const Text('Talk to Dabba'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                onPressed: onListen,
                icon: const Icon(Icons.record_voice_over_rounded, size: 18),
                label: const Text('Listen again'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                onPressed: onTour,
                icon: const Icon(Icons.tour_rounded, size: 18),
                label: const Text('Tour'),
              ),
              TextButton(onPressed: onHide, child: const Text('Hide Dabba')),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.title,
    required this.en,
    required this.ur,
    required this.tourStep,
    required this.tourTotal,
    required this.muted,
    required this.onMute,
    required this.onNext,
    required this.onSkip,
    required this.onClose,
    required this.onListen,
    required this.onTour,
    required this.onTalk,
    required this.onHide,
  });

  final String title;
  final String en;
  final String ur;
  final int? tourStep;
  final int tourTotal;
  final bool muted;
  final VoidCallback onMute,
      onNext,
      onSkip,
      onClose,
      onListen,
      onTour,
      onTalk,
      onHide;

  @override
  Widget build(BuildContext context) {
    final tour = tourStep != null;
    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: Colors.black26,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(22),
        topRight: Radius.circular(22),
        bottomLeft: Radius.circular(22),
        bottomRight: Radius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tour
                        ? 'Dabba\'s tour · ${tourStep! + 1}/$tourTotal · $title'
                        : title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Pma.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: muted ? 'Unmute Dabba' : 'Mute Dabba',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 20,
                  ),
                  onPressed: onMute,
                ),
                if (!tour)
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: onClose,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                en,
                style: const TextStyle(color: Pma.ink, height: 1.35),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                ur,
                textDirection: TextDirection.rtl,
                style: const TextStyle(color: Pma.inkSoft, height: 1.5),
              ),
            ),
            const SizedBox(height: 8),
            if (tour)
              Row(
                children: [
                  TextButton(onPressed: onSkip, child: const Text('Skip tour')),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Pma.ink,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onNext,
                    child: Text(tourStep! >= tourTotal - 1 ? 'Done' : 'Next'),
                  ),
                ],
              )
            else
              Wrap(
                spacing: 4,
                runSpacing: 0,
                children: [
                  TextButton.icon(
                    onPressed: onListen,
                    icon: const Icon(Icons.record_voice_over_rounded, size: 18),
                    label: const Text('Listen'),
                  ),
                  TextButton.icon(
                    onPressed: onTalk,
                    icon: const Icon(Icons.mic_rounded, size: 18),
                    label: const Text('Talk to me'),
                  ),
                  TextButton.icon(
                    onPressed: onTour,
                    icon: const Icon(Icons.tour_rounded, size: 18),
                    label: const Text('Tour'),
                  ),
                  TextButton(onPressed: onHide, child: const Text('Hide')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

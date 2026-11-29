import 'package:flutter/material.dart';

import '../../ui/dabba_guide.dart';
import '../../ui/pma_ui.dart';
import '../analytics/insights_screen.dart';
import '../assistant/assistant_screen.dart';
import '../dashboard/dashboard_screen.dart';
import 'today_screen.dart';

/// Signed-in home: Today, the voice assistant, AI insights and the full
/// section / admin tools, switched by a floating pill bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// The selected tab lives in [PmaNav.tab] so Dabba's tour can switch it.
  int get _index => PmaNav.tab.value;

  @override
  void initState() {
    super.initState();
    PmaNav.tab.addListener(_onTab);
    // Start on Today after each sign-in; deferred so listeners (Dabba) are
    // not notified while the tree is building.
    if (PmaNav.tab.value != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => PmaNav.tab.value = 0);
    }
  }

  @override
  void dispose() {
    PmaNav.tab.removeListener(_onTab);
    super.dispose();
  }

  void _onTab() {
    if (mounted) setState(() {});
  }

  /// Keeps the pages (and an open assistant conversation) alive when the
  /// window crosses the phone/desktop breakpoint.
  final _stackKey = GlobalKey();

  static const _items = [
    PillNavItem(Icons.home_rounded, 'Today'),
    PillNavItem(Icons.mic_rounded, 'Assistant'),
    PillNavItem(Icons.insights_rounded, 'Insights'),
    PillNavItem(Icons.grid_view_rounded, 'Sections'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      TodayScreen(onAsk: () => PmaNav.tab.value = 1),
      AssistantScreen(onHome: () => PmaNav.tab.value = 0),
      const InsightsScreen(),
      const DashboardScreen(),
    ];
    void go(int i) => PmaNav.tab.value = i;
    // Android Back: from another tab go to Today first; Back on Today leaves.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) PmaNav.tab.value = 0;
      },
      child: _shell(context, pages, go),
    );
  }

  Widget _shell(BuildContext context, List<Widget> pages, void Function(int) go) {
    final wide = MediaQuery.sizeOf(context).width >= pmaWideBreakpoint;
    if (wide) {
      return Scaffold(
        backgroundColor: Pma.canvas,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PillNavRail(items: _items, index: _index, onTap: go),
            Expanded(
              child: PmaFrame(
                maxWidth: 1180,
                child: IndexedStack(
                  key: _stackKey,
                  index: _index,
                  children: pages,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Pma.canvas,
      body: IndexedStack(key: _stackKey, index: _index, children: pages),
      bottomNavigationBar: PillNavBar(items: _items, index: _index, onTap: go),
    );
  }
}

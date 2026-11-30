import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/connectivity_provider.dart';
import '../../ui/dabba_guide.dart';
import '../../ui/dabba_mascot.dart';
import '../../ui/pma_ui.dart';
import '../analytics/insights_screen.dart';
import '../assistant/assistant_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../settings/settings_screen.dart';
import 'today_screen.dart';

/// Signed-in home: Today, the voice assistant, AI insights and the full
/// section / admin tools.
///
/// Phones: a floating pill bar at the bottom; pages push full screen.
/// Desktop: a persistent sidebar that blends with the page, and pages open in
/// the content area next to it (a nested navigator), like a desktop app.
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

  void _go(int i) {
    // Desktop: picking a section of the app closes any page opened inside it.
    PmaNav.contentKey.currentState?.popUntil((r) => r.isFirst);
    PmaNav.tab.value = i;
  }

  @override
  Widget build(BuildContext context) {
    // Android Back: from another tab go to Today first; Back on Today leaves.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) PmaNav.tab.value = 0;
      },
      child: _shell(context),
    );
  }

  Widget _shell(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final stack = _TabStack(key: _stackKey);
    if (width >= pmaWideBreakpoint) {
      return Scaffold(
        backgroundColor: Pma.canvas,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SideNav(
              items: _items,
              index: _index,
              onTap: _go,
              expanded: width >= 1200,
            ),
            Expanded(
              child: ClipRect(
                // System Back (tablets) closes pages in the content area first.
                child: NavigatorPopHandler(
                  onPopWithResult: (_) =>
                      PmaNav.contentKey.currentState?.maybePop(),
                  child: Navigator(
                    key: PmaNav.contentKey,
                    observers: [PmaNav.contentObserver],
                    onGenerateRoute: (_) => PageRouteBuilder<void>(
                      pageBuilder: (_, _, _) =>
                          PmaFrame(maxWidth: 1240, child: stack),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Pma.canvas,
      body: stack,
      bottomNavigationBar: PillNavBar(items: _items, index: _index, onTap: _go),
    );
  }
}

/// The four tab pages. Listens to [PmaNav.tab] itself so it also updates
/// inside the desktop content navigator's first route.
class _TabStack extends StatelessWidget {
  const _TabStack({super.key});

  static final _pages = <Widget>[
    TodayScreen(onAsk: () => PmaNav.tab.value = 1),
    AssistantScreen(onHome: () => PmaNav.tab.value = 0),
    const InsightsScreen(),
    const DashboardScreen(),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: PmaNav.tab,
    builder: (_, i, _) => IndexedStack(index: i, children: _pages),
  );
}

/// Desktop sidebar: flush with the window edge (no floating card), white on
/// the warm canvas with a hairline divider, labelled items, an "Ask Dabba"
/// card and the signed-in user at the bottom. Collapses to icons with small
/// labels on narrower windows.
class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.items,
    required this.index,
    required this.onTap,
    required this.expanded,
  });

  final List<PillNavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final online = context.watch<ConnectivityProvider>().isOnline;
    final name = user?.username ?? 'Operator';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: expanded ? 248 : 92,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          right: BorderSide(color: Pma.ink.withValues(alpha: 0.07)),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Brand.
            Padding(
              padding: EdgeInsets.fromLTRB(
                expanded ? 20 : 0,
                22,
                expanded ? 16 : 0,
                18,
              ),
              child: Row(
                mainAxisAlignment: expanded
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/images/pma_mark.png',
                      width: 44,
                      height: 44,
                      semanticLabel: 'PMA',
                    ),
                  ),
                  if (expanded) ...[
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PMA',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                              color: Pma.ink,
                              letterSpacing: 1,
                            ),
                          ),
                          Text(
                            'Packing & Monitoring',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Pma.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (expanded)
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 4, 16, 8),
                child: Text(
                  'MENU',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Pma.inkSoft,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            for (var i = 0; i < items.length; i++) _item(items[i], i),
            const Spacer(),
            // Ask Dabba.
            Padding(
              padding: EdgeInsets.symmetric(horizontal: expanded ? 14 : 10),
              child: Semantics(
                button: true,
                label: 'Ask Dabba about this page',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => PmaNav.explain?.call(),
                    child: Ink(
                      padding: EdgeInsets.all(expanded ? 12 : 8),
                      decoration: BoxDecoration(
                        gradient: Pma.heroGradient,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: expanded
                          ? const Row(
                              children: [
                                Dabba(mood: DabbaMood.happy, size: 44),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Need help?',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'Dabba explains this page',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : const Center(
                              child: Dabba(mood: DabbaMood.happy, size: 44),
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: Pma.ink.withValues(alpha: 0.07)),
            // Signed-in user.
            PopupMenuButton<String>(
              tooltip: 'Account',
              position: PopupMenuPosition.over,
              onSelected: (v) {
                if (v == 'settings') {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                }
                if (v == 'logout') context.read<AuthProvider>().logout();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'settings',
                  child: ListTile(
                    leading: Icon(Icons.settings_outlined),
                    title: Text('Settings'),
                  ),
                ),
                PopupMenuItem(
                  value: 'logout',
                  child: ListTile(
                    leading: Icon(Icons.logout_rounded),
                    title: Text('Sign out'),
                  ),
                ),
              ],
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: expanded ? 16 : 0,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisAlignment: expanded
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: Pma.flame.withValues(alpha: 0.15),
                          child: Text(
                            name.isEmpty ? 'P' : name[0].toUpperCase(),
                            style: const TextStyle(
                              color: Pma.ember,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: online ? Pma.good : Pma.warn,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (expanded) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Pma.ink,
                              ),
                            ),
                            Text(
                              '${user?.role ?? ''} · ${online ? 'Online' : 'Offline'}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Pma.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.unfold_more_rounded,
                        size: 18,
                        color: Pma.inkSoft,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(PillNavItem item, int i) {
    final active = i == index;
    final fg = active ? Pma.ember : Pma.inkSoft;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: expanded ? 12 : 10,
        vertical: 3,
      ),
      child: Semantics(
        button: true,
        selected: active,
        label: item.label,
        excludeSemantics: true,
        // Screen readers activate the tab through this action.
        onTap: () => onTap(i),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onTap(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: expanded ? 46 : 60,
            decoration: BoxDecoration(
              color: active
                  ? Pma.flame.withValues(alpha: 0.11)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: expanded
                ? Row(
                    children: [
                      // Accent bar on the active item.
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 4,
                        height: active ? 22 : 0,
                        margin: const EdgeInsets.only(left: 2, right: 10),
                        decoration: BoxDecoration(
                          color: Pma.ember,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Icon(item.icon, color: fg, size: 22),
                      const SizedBox(width: 12),
                      Text(
                        item.label,
                        style: TextStyle(
                          color: active ? Pma.ink : Pma.inkSoft,
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(item.icon, color: fg, size: 22),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 11,
                          color: fg,
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

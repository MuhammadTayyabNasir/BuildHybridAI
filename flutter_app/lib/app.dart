import 'ui/dabba_guide.dart';
import 'ui/dabba_mascot.dart';
import 'ui/pma_ui.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/constants/app_theme.dart';
import 'providers/auth_provider.dart';
import 'screens/auth/login_screen.dart';
import 'automations/automation_host.dart';
import 'screens/home/home_shell.dart';
import 'widgets/shift_monitor.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  // PMA screens use the light palette in lib/ui/pma_ui.dart; dark mode
  // returns once those screens get dark tokens.
  final ThemeMode _themeMode = ThemeMode.light;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().checkAuth();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return MaterialApp(
      title: 'PMA — Packing & Monitoring',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      navigatorKey: PmaNav.navigatorKey,
      navigatorObservers: [PmaNav.observer],
      // Dabba floats above every signed-in screen and can explain it.
      builder: (context, child) => Stack(
        children: [
          child ?? const SizedBox.shrink(),
          if (auth.state == AuthState.authenticated) const DabbaGuide(),
        ],
      ),
      home: _buildHome(auth),
    );
  }

  Widget _buildHome(AuthProvider auth) {
    switch (auth.state) {
      case AuthState.initial:
      case AuthState.loading:
        return const _SplashScreen();
      case AuthState.authenticated:
        return const ShiftMonitor(child: AutomationHost(child: HomeShell()));
      case AuthState.unauthenticated:
      case AuthState.error:
        return const LoginScreen();
    }
  }
}

/// Shown while Firebase, the local database and the session load: the
/// animated PMA logo breathes, Dabba waves, and a bar shows progress.
class _SplashScreen extends StatefulWidget {
  const _SplashScreen();

  @override
  State<_SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<_SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: Pma.heroGradient),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: Tween(
                  begin: 0.96,
                  end: 1.04,
                ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Image.asset(
                    'assets/images/pma_logo_anim.gif',
                    width: 220,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Dabba(mood: DabbaMood.happy, size: 64),
              const SizedBox(height: 10),
              const Text(
                'Getting the factory floor ready…',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    color: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

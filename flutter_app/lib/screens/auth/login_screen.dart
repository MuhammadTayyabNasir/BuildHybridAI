import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/entries_provider.dart';
import '../../services/demo_data.dart';
import '../../services/firestore_service.dart';
import '../../services/local_storage_service.dart';
import '../../ui/dabba_mascot.dart';
import '../../ui/pma_ui.dart';

/// Animated sign-in: a drifting warm background with floating snack packs,
/// a staggered entrance (claw drops in, logo pops, card slides up), Dabba
/// waving over the card, and tabs for signing in or creating a demo account.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _signUp = false;
  String? _signUpError;

  /// Plays once: the staggered entrance.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  /// Loops: background drift and floating packs.
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (still) {
      _intro.value = 1;
      _drift.stop();
    } else {
      if (_intro.value == 0 && !_intro.isAnimating) _intro.forward();
      if (!_drift.isAnimating) _drift.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _drift.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    // A real sign-in never sees demo rows left on this device.
    await DemoData.clear(context.read<LocalStorageService>());
    if (!mounted) return;
    await context.read<AuthProvider>().login(
      _usernameCtrl.text.trim(),
      _passwordCtrl.text,
    );
    // error is displayed inline via auth.errorMessage watched in build()
  }

  Future<void> _createAccount() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _signUpError = null);
    await DemoData.clear(context.read<LocalStorageService>());
    if (!mounted) return;
    final err = await context.read<AuthProvider>().signUp(
      _usernameCtrl.text.trim(),
      _passwordCtrl.text,
    );
    if (mounted && err != null) setState(() => _signUpError = err);
  }

  Future<void> _demo() async {
    final local = context.read<LocalStorageService>();
    if (!DemoData.canStart(local)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The demo is available on a device or browser where nobody has signed in.',
          ),
        ),
      );
      return;
    }
    final demo = DemoData(
      context.read<LocalStorageService>(),
      context.read<FirestoreService>(),
      context.read<EntriesProvider>(),
    );
    await context.read<AuthProvider>().startDemo(
      DemoData.user,
      demo.ensureSeeded,
    );
  }

  /// 0→1 progress of one entrance step between [start] and [end] (0..1).
  Animation<double> _step(
    double start,
    double end, {
    Curve curve = Curves.easeOutCubic,
  }) => CurvedAnimation(
    parent: _intro,
    curve: Interval(start, end, curve: curve),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width > 600;
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      body: AnimatedBuilder(
        animation: _drift,
        builder: (context, child) => _Backdrop(t: _drift.value, child: child!),
        // The scroll view spans the whole window, so the mouse wheel works
        // anywhere on desktop; the content stays centred.
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport.maxHeight - 36),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isWide ? 440 : double.infinity,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildHero(),
                        const SizedBox(height: 18),
                        _buildCard(auth),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    final claw = _step(0.0, 0.45, curve: Curves.easeOutBack);
    final logo = _step(0.15, 0.55, curve: Curves.elasticOut);
    final tag = _step(0.4, 0.7);
    final pills = _step(0.5, 0.85);
    return Column(
      children: [
        SizedBox(
          width: 270,
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The claw drops in from above, then keeps floating.
              AnimatedBuilder(
                animation: claw,
                builder: (_, child) => Positioned(
                  right: 0,
                  top: -120 * (1 - claw.value),
                  child: Opacity(
                    opacity: claw.value.clamp(0.0, 1.0),
                    child: child,
                  ),
                ),
                child: const Pma3d('login_hero', size: 148),
              ),
              // The logo pops in with a little bounce.
              Positioned(
                left: 12,
                bottom: 4,
                child: ScaleTransition(
                  scale: logo,
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 24,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Image.asset(
                        'assets/images/pma_logo.png',
                        fit: BoxFit.cover,
                        semanticLabel:
                            'PMA, Packing and Monitoring App, Hybrid AI and Voice',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _FadeUp(
          animation: tag,
          child: const Text(
            'Speak it. Check it. Save it.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ),
        const SizedBox(height: 4),
        _FadeUp(
          animation: tag,
          child: const Text(
            'Voice logbook for snack-factory floors',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        const SizedBox(height: 10),
        _FadeUp(
          animation: pills,
          child: const Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              TrendPill(label: 'Gemini Nano 4 on-device', onDark: true),
              TrendPill(label: 'اردو · English', onDark: true),
              TrendPill(label: 'Works offline', onDark: true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Judges: the demo is the first thing on screen, no scrolling.
        _FadeUp(
          animation: pills,
          child: _DemoButton(
            onPressed: context.watch<AuthProvider>().state == AuthState.loading
                ? null
                : _demo,
          ),
        ),
        const SizedBox(height: 6),
        _FadeUp(
          animation: pills,
          child: const Text(
            'No account needed · three weeks of sample data · stays on this device',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontSize: 11.5),
          ),
        ),
      ],
    );
  }

  Widget _buildCard(AuthProvider auth) {
    final card = _step(0.45, 1.0);
    final loading = auth.state == AuthState.loading;
    final error = _signUp ? _signUpError : auth.errorMessage;
    return _FadeUp(
      animation: card,
      distance: 60,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Frosted glass card over the moving backdrop.
          Container(
            margin: const EdgeInsets.only(top: 22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x29000000),
                  blurRadius: 30,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.80),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.7),
                      width: 1.2,
                    ),
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Tabs(
                          signUp: _signUp,
                          onChanged: (v) => setState(() {
                            _signUp = v;
                            _signUpError = null;
                            _formKey.currentState?.reset();
                          }),
                        ),
                        const SizedBox(height: 16),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: Text(
                            _signUp
                                ? 'Make your own account to try PMA with real, synced data.'
                                : 'Welcome back. Sign in with your username.',
                            key: ValueKey(_signUp),
                            style: const TextStyle(
                              color: Pma.inkSoft,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _usernameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          autofillHints: const [AutofillHints.username],
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Enter a username'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _passwordCtrl,
                          obscureText: _obscure,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscure
                                  ? 'Show password'
                                  : 'Hide password',
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                          ),
                          autofillHints: [
                            _signUp
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          textInputAction: _signUp
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onFieldSubmitted: (_) => _signUp ? null : _login(),
                          validator: (v) {
                            if (v == null || v.isEmpty) {
                              return 'Enter a password';
                            }
                            if (_signUp && v.length < 6) {
                              return 'At least 6 characters';
                            }
                            return null;
                          },
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                          child: _signUp
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: TextFormField(
                                    controller: _confirmCtrl,
                                    obscureText: _obscure,
                                    decoration: const InputDecoration(
                                      labelText: 'Confirm password',
                                      prefixIcon: Icon(
                                        Icons.lock_reset_outlined,
                                      ),
                                    ),
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _createAccount(),
                                    validator: (v) => v != _passwordCtrl.text
                                        ? 'Passwords do not match'
                                        : null,
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                        const SizedBox(height: 16),
                        if (error != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Pma.bad.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Pma.bad.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  color: Pma.bad,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    error,
                                    style: const TextStyle(
                                      color: Pma.bad,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Pma.ink,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: loading
                                ? null
                                : (_signUp ? _createAccount : _login),
                            child: loading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    _signUp ? 'Create account' : 'Sign in',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Dabba peeks over the card and waves.
          const Positioned(
            right: 14,
            top: -34,
            child: IgnorePointer(child: Dabba(mood: DabbaMood.happy, size: 64)),
          ),
        ],
      ),
    );
  }
}

/// Warm gradient that slowly shifts, with drifting glow orbs and snack packs
/// floating up in the background.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.t, required this.child});
  final double t;
  final Widget child;

  static const _packs = [
    'sec_chips',
    'sec_peri_peri',
    'sec_nimko',
    'sec_wafer',
    'sec_chocolate',
  ];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final a = t * 2 * math.pi;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-1 + 0.4 * math.sin(a), -1),
          end: Alignment(1, 1 + 0.4 * math.cos(a)),
          colors: const [
            Color(0xFFFFA24C),
            Color(0xFFFF6A3D),
            Color(0xFFE8431F),
          ],
        ),
      ),
      child: Stack(
        children: [
          _orb(
            size.width * 0.75 + 30 * math.sin(a),
            -60 + 20 * math.cos(a),
            220,
            0.16,
          ),
          _orb(
            -80 + 25 * math.cos(a),
            size.height * 0.55 + 30 * math.sin(a),
            260,
            0.10,
          ),
          _orb(
            size.width * 0.3 + 20 * math.sin(a * 2),
            size.height * 0.85,
            180,
            0.08,
          ),
          // Snack packs floating up, each on its own lane and speed.
          for (var i = 0; i < _packs.length; i++) _floatingPack(size, i),
          child,
        ],
      ),
    );
  }

  Widget _orb(double x, double y, double d, double alpha) => Positioned(
    left: x,
    top: y,
    child: Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
      ),
    ),
  );

  Widget _floatingPack(Size size, int i) {
    final speed = 0.6 + i * 0.15;
    final p = (t * speed + i / _packs.length) % 1.0;
    final lane = [0.06, 0.82, 0.22, 0.68, 0.45][i];
    final y = size.height * (1.05 - p * 1.25);
    final x = size.width * lane + 18 * math.sin((p + i) * 2 * math.pi);
    return Positioned(
      left: x,
      top: y,
      child: Opacity(
        opacity: 0.22,
        child: Transform.rotate(
          angle: math.sin((p + i) * 2 * math.pi) * 0.4,
          child: Image.asset(
            Pma3d.path(_packs[i]),
            width: 54,
            height: 54,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class _FadeUp extends StatelessWidget {
  const _FadeUp({
    required this.animation,
    required this.child,
    this.distance = 24,
  });
  final Animation<double> animation;
  final Widget child;
  final double distance;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (_, c) => Opacity(
      opacity: animation.value.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, distance * (1 - animation.value)),
        child: c,
      ),
    ),
    child: child,
  );
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.signUp, required this.onChanged});
  final bool signUp;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value) => Expanded(
      child: Semantics(
        button: true,
        selected: signUp == value,
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: signUp == value ? Pma.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(21),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: signUp == value ? Colors.white : Pma.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Pma.canvas,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        children: [tab('Sign in', false), tab('Create account', true)],
      ),
    );
  }
}

class _DemoButton extends StatelessWidget {
  const _DemoButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Ink(
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onPressed,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.play_circle_fill_rounded, color: Pma.ember),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Try the demo, no login',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Pma.ember,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

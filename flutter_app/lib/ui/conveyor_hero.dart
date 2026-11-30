import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'pma_ui.dart';

/// Animated Today hero: a packing belt that carries the five products
/// (chips, peri peri, nimko, wafer, chocolate) past a thermometer whose
/// mercury rises and falls and a humidity drop that pulses. Stops moving when
/// the system asks for reduced motion.
class ConveyorHero extends StatefulWidget {
  const ConveyorHero({super.key, this.width = 170, this.height = 136});

  final double width;
  final double height;

  @override
  State<ConveyorHero> createState() => _ConveyorHeroState();
}

class _ConveyorHeroState extends State<ConveyorHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  static const _packs = [
    'sec_chips',
    'sec_peri_peri',
    'sec_nimko',
    'sec_wafer',
    'sec_chocolate',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width;
    final h = widget.height;
    final beltTop = h * 0.66;
    final beltH = h * 0.16;
    final pack = h * 0.30;
    // The belt starts right of the thermometer.
    final beltLeft = w * 0.16;
    final beltW = w - beltLeft;
    // Packs move left to right, one belt length every 7 s, evenly spaced.
    final spacing = (beltW + pack) / _packs.length;

    return Semantics(
      label:
          'Packing belt carrying chips, peri peri, nimko, wafer and chocolate',
      child: SizedBox(
        width: w,
        height: h,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Belt body with moving stripes and turning rollers.
                Positioned(
                  left: beltLeft,
                  right: 0,
                  top: beltTop,
                  height: beltH,
                  child: CustomPaint(painter: _BeltPainter(t)),
                ),
                // Legs.
                for (final x in [
                  beltLeft + beltW * 0.18,
                  beltLeft + beltW * 0.82,
                ])
                  Positioned(
                    left: x - 4,
                    top: beltTop + beltH - 2,
                    width: 8,
                    height: h - beltTop - beltH,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Pma.ink.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                // Packs riding the belt; clipped so they slide in and out.
                Positioned(
                  left: beltLeft,
                  right: 0,
                  top: beltTop - pack - 2,
                  height: pack + 4,
                  child: ClipRect(
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        for (var i = 0; i < _packs.length; i++)
                          Positioned(
                            left:
                                ((t * (beltW + pack) + i * spacing) %
                                    (beltW + pack)) -
                                pack,
                            // A tiny bump as each pack crosses a roller.
                            top:
                                2 -
                                2 *
                                    math
                                        .sin(
                                          ((t * 5) + i / _packs.length) *
                                              2 *
                                              math.pi,
                                        )
                                        .abs(),
                            width: pack,
                            height: pack,
                            child: Image.asset(
                              Pma3d.path(_packs[i]),
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Thermometer: mercury breathes between ~45% and ~80%.
                Positioned(
                  left: w * 0.02,
                  top: 0,
                  width: h * 0.17,
                  height: beltTop - pack * 0.15,
                  child: CustomPaint(
                    painter: _ThermometerPainter(
                      0.62 + 0.18 * math.sin(t * 2 * math.pi),
                    ),
                  ),
                ),
                // Humidity drop pulses and drips a tiny droplet.
                Positioned(
                  right: w * 0.02,
                  top: h * 0.04,
                  child: Transform.scale(
                    scale: 1 + 0.08 * math.sin(t * 4 * math.pi),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Icon(
                        Icons.water_drop_rounded,
                        color: const Color(0xFF7CF5D6),
                        size: h * 0.17,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BeltPainter extends CustomPainter {
  _BeltPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final body = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(r),
    );
    canvas.drawRRect(body, Paint()..color = Pma.ink);
    // Moving tread stripes.
    canvas.save();
    canvas.clipRRect(body.deflate(3));
    final stripe = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 3;
    const gap = 12.0;
    final shift = (t * size.width * 1.0) % gap;
    for (var x = -gap + shift; x < size.width + gap; x += gap) {
      canvas.drawLine(Offset(x, 3), Offset(x - 5, size.height - 3), stripe);
    }
    canvas.restore();
    // Mint status light in the middle.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: size.center(Offset.zero),
          width: size.width * 0.18,
          height: 4,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF7CF5D6),
    );
    // Rollers with turning spokes.
    for (final cx in [r, size.width - r]) {
      final c = Offset(cx, r);
      canvas.drawCircle(c, r - 2, Paint()..color = Pma.flame);
      canvas.drawCircle(c, r * 0.35, Paint()..color = Pma.ink);
      final spoke = Paint()
        ..color = Pma.sun
        ..strokeWidth = 2;
      for (var k = 0; k < 3; k++) {
        final a = t * 2 * math.pi * 6 + k * 2 * math.pi / 3;
        canvas.drawLine(
          c,
          c + Offset(math.cos(a), math.sin(a)) * (r - 3),
          spoke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BeltPainter old) => old.t != t;
}

class _ThermometerPainter extends CustomPainter {
  _ThermometerPainter(this.level);
  final double level;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final bulbR = w * 0.5;
    final tubeW = w * 0.46;
    final tube = RRect.fromRectAndRadius(
      Rect.fromLTWH((w - tubeW) / 2, 0, tubeW, size.height - bulbR * 1.4),
      Radius.circular(tubeW / 2),
    );
    final glass = Paint()..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawRRect(tube, glass);
    final bulb = Offset(w / 2, size.height - bulbR);
    canvas.drawCircle(bulb, bulbR, glass);
    // Mercury.
    final red = Paint()..color = Pma.bad;
    final inner = tube.deflate(3);
    final top = inner.bottom - inner.height * level.clamp(0.0, 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(inner.left, top, inner.right, inner.bottom + bulbR),
        Radius.circular(inner.width / 2),
      ),
      red,
    );
    canvas.drawCircle(bulb, bulbR - 3, red);
    // Tick marks.
    final tick = Paint()
      ..color = Pma.ink.withValues(alpha: 0.35)
      ..strokeWidth = 1.2;
    for (var i = 1; i < 5; i++) {
      final y = inner.top + inner.height * i / 5;
      canvas.drawLine(
        Offset(tube.right + 1, y),
        Offset(tube.right + 4, y),
        tick,
      );
    }
  }

  @override
  bool shouldRepaint(_ThermometerPainter old) => old.level != level;
}

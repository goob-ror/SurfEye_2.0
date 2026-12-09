import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Animated, fully vector SurfEye logo for the intro / splash screen.
///
/// Sequence (default 3.4 s):
///   substrate → dial ring + ticks → camera drops in → light cone →
///   droplet falls and settles → tangent lines + θ → orange & green
///   "eye" arcs sweep → SURF-EYE lettering draws on → E bars colour in.
///
/// Draw it on a light background (the logo's navy parts need contrast).
/// Call [onCompleted] to navigate away when the animation ends.
class SurfEyeLogoAnimation extends StatefulWidget {
  const SurfEyeLogoAnimation({
    super.key,
    this.duration = const Duration(milliseconds: 3400),
    this.onCompleted,
    this.autoplay = true,
    this.progress,
  });

  final Duration duration;
  final VoidCallback? onCompleted;
  final bool autoplay;

  /// If set, the animation is frozen at this progress (0–1). Useful for
  /// previews, golden tests or a static logo (progress: 1).
  final double? progress;

  /// Width / height of the logo artwork.
  static const double aspectRatio =
      _LogoPainter.contentW / _LogoPainter.contentH;

  @override
  State<SurfEyeLogoAnimation> createState() => _SurfEyeLogoAnimationState();
}

class _SurfEyeLogoAnimationState extends State<SurfEyeLogoAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onCompleted?.call();
    });
    if (widget.progress != null) {
      _c.value = widget.progress!.clamp(0.0, 1.0);
    } else if (widget.autoplay) {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(covariant SurfEyeLogoAnimation old) {
    super.didUpdateWidget(old);
    if (widget.progress != null) _c.value = widget.progress!.clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: SurfEyeLogoAnimation.aspectRatio,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(painter: _LogoPainter(_c.value)),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Painter — all geometry is in "design units" traced from the 1932-px logo.
// ═════════════════════════════════════════════════════════════════════════════

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.t);

  final double t;

  // Artwork bounds in design units.
  static const double contentX = 80, contentY = 280;
  static const double contentW = 1790, contentH = 1270;

  // Brand colours (sampled from the logo).
  static const navy = Color(0xFF193759);
  static const blue = Color(0xFF2D83BC);
  static const orange = Color(0xFFED6710);
  static const orangeLight = Color(0xFFF7891F);
  static const green = Color(0xFF1E992E);
  static const greenLight = Color(0xFF4DB848);
  static const slab = Color(0xFF4A5662);

  // Key geometry.
  static const Offset dialC = Offset(998, 948);
  static const double dialR = 538;
  static const double baseY = 1166; // droplet contact line
  static const double dropL = 812, dropR = 1198, dropTop = 985;
  static const double axisX = 1005;

  // ── timeline helpers ───────────────────────────────────────────────────────
  double _seg(double a, double b, [Curve curve = Curves.easeInOutCubic]) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    return curve.transform((t - a) / (b - a));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / contentW, size.height / contentH);
    canvas.save();
    canvas.translate(
      (size.width - contentW * s) / 2,
      (size.height - contentH * s) / 2,
    );
    canvas.scale(s);
    canvas.translate(-contentX, -contentY);

    _paintEyeArcs(canvas);
    _paintCone(canvas);
    _paintDial(canvas);
    _paintTangents(canvas);
    _paintDroplet(canvas);
    _paintSubstrate(canvas);
    _paintCamera(canvas);
    _paintText(canvas);

    canvas.restore();
  }

  // ── 1. substrate ──────────────────────────────────────────────────────────
  void _paintSubstrate(Canvas canvas) {
    final p = _seg(0.00, 0.10, Curves.easeOutCubic);
    if (p == 0) return;
    canvas.save();
    // Grow outwards from the centre.
    canvas.translate(axisX, baseY);
    canvas.scale(p, 1);
    canvas.translate(-axisX, -baseY);

    final slabPath = Path()
      ..moveTo(530, 1180)
      ..lineTo(1465, 1180)
      ..lineTo(1430, 1264)
      ..lineTo(566, 1264)
      ..close();
    canvas.drawPath(slabPath, Paint()..color = slab);

    // Diagonal hatching.
    canvas.save();
    canvas.clipPath(slabPath);
    final hatch = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..strokeWidth = 4;
    for (double x = 520; x < 1520; x += 52) {
      canvas.drawLine(Offset(x, 1268), Offset(x + 60, 1176), hatch);
    }
    canvas.restore();

    canvas.drawPath(
      slabPath,
      Paint()
        ..color = navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round,
    );
    // Surface plate line.
    canvas.drawLine(
      const Offset(545, 1170),
      const Offset(1450, 1170),
      Paint()
        ..color = navy
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  // ── 2. dial ring + ticks ──────────────────────────────────────────────────
  static const double _ringStart = 155.6 * math.pi / 180;
  static const double _ringSweep = 228.8 * math.pi / 180;

  void _paintDial(Canvas canvas) {
    final p = _seg(0.05, 0.30);
    if (p == 0) return;

    final ring = Path()
      ..addArc(
        Rect.fromCircle(center: dialC, radius: dialR),
        _ringStart,
        _ringSweep,
      );
    canvas.drawPath(
      _trim(ring, p),
      Paint()
        ..color = navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round,
    );

    // Ticks appear as the ring sweeps past them.
    final tick = Paint()
      ..color = navy
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.butt;
    const n = 46;
    final reached = _ringStart + _ringSweep * p;
    for (var i = 0; i <= n; i++) {
      final a = _ringStart + 0.04 + (_ringSweep - 0.08) * i / n;
      if (a > reached) break;
      final long = i % 5 == 0;
      final r0 = dialR - 14;
      final r1 = r0 - (long ? 62 : 34);
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(dialC + d * r0, dialC + d * r1, tick);
    }
  }

  // ── 3. camera ─────────────────────────────────────────────────────────────
  void _paintCamera(Canvas canvas) {
    final p = _seg(0.22, 0.36, Curves.easeOutBack);
    if (p == 0) return;
    final fade = _seg(0.22, 0.28);
    canvas.save();
    canvas.translate(0, (1 - p) * -260);

    final body = Paint()..color = navy.withValues(alpha: fade);
    final ring = Paint()
      ..color = const Color(0xFF2A4C74).withValues(alpha: fade);

    // Mount, body, lens barrel.
    canvas.drawRRect(
      RRect.fromLTRBR(966, 360, 1046, 440, const Radius.circular(8)),
      body,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(916, 446, 1100, 596, const Radius.circular(16)),
      body,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(938, 590, 1078, 652, const Radius.circular(8)),
      body,
    );
    canvas.drawRect(const Rect.fromLTRB(938, 604, 1078, 614), ring);
    canvas.drawRect(const Rect.fromLTRB(938, 628, 1078, 636), ring);
    canvas.drawRRect(
      RRect.fromLTRBR(948, 650, 1068, 690, const Radius.circular(10)),
      body,
    );

    // Lens icon.
    final white = Paint()
      ..color = Colors.white.withValues(alpha: fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    canvas.drawCircle(const Offset(1008, 520), 30, white);
    canvas.drawCircle(const Offset(1008, 520), 11, white..strokeWidth = 7);

    // Lens glow once the cone is on.
    final glow = _seg(0.34, 0.42);
    if (glow > 0) {
      canvas.drawOval(
        const Rect.fromLTRB(962, 680, 1054, 700),
        Paint()
          ..color = blue.withValues(alpha: 0.9 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    canvas.restore();
  }

  // ── 4. light cone + optical axis ──────────────────────────────────────────
  void _paintCone(Canvas canvas) {
    final p = _seg(0.34, 0.46, Curves.easeOutCubic);
    if (p == 0) return;
    const top = 690.0;
    final bottom = top + (baseY - top) * p;

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, top, 2000, bottom));
    final cone = Path()
      ..moveTo(966, top)
      ..lineTo(1050, top)
      ..lineTo(1262, baseY)
      ..lineTo(750, baseY)
      ..close();
    canvas.drawPath(
      cone,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, top),
          const Offset(0, baseY),
          [blue.withValues(alpha: 0.45), blue.withValues(alpha: 0.05)],
        ),
    );
    canvas.restore();

    // Cone edge rays (dashed) and the vertical optical axis.
    final dash = Paint()
      ..color = blue
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    final rays = _seg(0.36, 0.50);
    _dashed(
      canvas,
      Path()
        ..moveTo(958, top)
        ..lineTo(706, baseY),
      rays,
      dash,
    );
    _dashed(
      canvas,
      Path()
        ..moveTo(1052, top)
        ..lineTo(1302, baseY),
      rays,
      dash,
    );
    _dashed(
      canvas,
      Path()
        ..moveTo(axisX, top + 10)
        ..lineTo(axisX, baseY),
      _seg(0.38, 0.50),
      Paint()
        ..color = navy
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke,
      dashLen: 20,
      gapLen: 14,
    );
  }

  // ── 5. droplet ────────────────────────────────────────────────────────────
  void _paintDroplet(Canvas canvas) {
    final fall = _seg(0.44, 0.52, Curves.easeInQuad);
    if (fall == 0) return;

    final settle = _seg(0.52, 0.68, Curves.linear);
    if (settle == 0) {
      // Falling bead.
      final y = 700 + (baseY - 26 - 700) * fall;
      final c = Offset(axisX, y);
      canvas.drawCircle(
        c,
        24,
        Paint()
          ..shader = ui.Gradient.radial(c - const Offset(8, 8), 30, [
            const Color(0xFF8ACFF6),
            blue,
          ]),
      );
      return;
    }

    final sy = const ElasticOutCurve(0.55).transform(settle);
    final sx = 0.35 + 0.65 * Curves.easeOutBack.transform(settle);

    canvas.save();
    canvas.translate(axisX, baseY);
    canvas.scale(sx, sy);
    canvas.translate(-axisX, -baseY);

    final dome = Path()
      ..moveTo(dropL, baseY)
      ..cubicTo(796, 1060, 886, dropTop, axisX, dropTop)
      ..cubicTo(1124, dropTop, 1214, 1060, dropR, baseY)
      ..close();
    canvas.drawPath(
      dome,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(860, 990),
          const Offset(1150, 1170),
          const [Color(0xFF7CC4F2), Color(0xFF2D83BC), Color(0xFF16509E)],
          const [0.0, 0.45, 1.0],
        ),
    );
    canvas.drawPath(
      dome,
      Paint()
        ..color = navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    canvas.restore();

    // Glint pops in after the drop settles, with a short sparkle.
    final glint = _seg(0.62, 0.72, Curves.easeOutBack);
    if (glint > 0) {
      canvas.save();
      canvas.translate(948, 1026);
      canvas.rotate(-0.55);
      canvas.scale(glint);
      canvas.drawOval(
        const Rect.fromLTRB(-34, -12, 34, 12),
        Paint()..color = Colors.white.withValues(alpha: 0.92),
      );
      canvas.restore();
      canvas.drawCircle(
        const Offset(912, 1062),
        7 * glint,
        Paint()..color = Colors.white.withValues(alpha: 0.75),
      );
      final sparkle = _seg(0.94, 1.0, Curves.easeInOut);
      if (sparkle > 0 && sparkle < 1) {
        final a = math.sin(sparkle * math.pi);
        final sp = Paint()
          ..color = Colors.white.withValues(alpha: a)
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        const c = Offset(948, 1026);
        final r = 46 * a;
        canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), sp);
        canvas.drawLine(c - Offset(0, r), c + Offset(0, r), sp);
      }
    }
  }

  // ── 6. tangent lines + θ ──────────────────────────────────────────────────
  void _paintTangents(Canvas canvas) {
    final p = _seg(0.62, 0.74);
    if (p == 0) return;
    final paint = Paint()
      ..color = blue
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    _dashed(
      canvas,
      Path()
        ..moveTo(dropL, baseY)
        ..lineTo(640, 875),
      p,
      paint,
    );
    _dashed(
      canvas,
      Path()
        ..moveTo(dropR, baseY)
        ..lineTo(1370, 875),
      p,
      paint,
    );

    final a = _seg(0.70, 0.78);
    if (a == 0) return;
    // θ drawn as a vector glyph (oval + bar) so it needs no font.
    final theta = Paint()
      ..color = navy.withValues(alpha: a)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    for (final pos in const [Offset(683, 1074), Offset(1325, 1074)]) {
      canvas.drawOval(
        Rect.fromCenter(center: pos, width: 32, height: 52),
        theta,
      );
      canvas.drawLine(
        pos - const Offset(14, 0),
        pos + const Offset(14, 0),
        theta,
      );
    }
  }

  // ── 7. orange & green eye arcs ────────────────────────────────────────────
  static const Offset _arcC = Offset(1000, 880);

  void _paintEyeArcs(Canvas canvas) {
    final po = _seg(0.64, 0.84, Curves.easeInOutCubic);
    final pg = _seg(0.70, 0.88, Curves.easeInOutCubic);

    if (po > 0) {
      final orangeArc = Path()
        ..moveTo(1250, 346)
        ..cubicTo(880, 226, 380, 350, 100, 852)
        ..cubicTo(250, 1050, 400, 1196, 568, 1268)
        ..cubicTo(420, 1176, 296, 1040, 222, 858)
        ..cubicTo(480, 452, 940, 282, 1250, 346)
        ..close();
      _sweepReveal(canvas, orangeArc, 132, 168, po, () {
        canvas.drawPath(
          orangeArc,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(100, 850),
              const Offset(1250, 346),
              const [orange, orangeLight],
            ),
        );
      });
    }
    if (pg > 0) {
      final greenArc = Path()
        ..moveTo(1080, 374)
        ..cubicTo(1450, 400, 1700, 652, 1842, 852)
        ..cubicTo(1700, 1052, 1560, 1182, 1424, 1268)
        ..cubicTo(1578, 1150, 1700, 1002, 1762, 860)
        ..cubicTo(1650, 700, 1450, 452, 1080, 374)
        ..close();
      _sweepReveal(canvas, greenArc, 272, 134, pg, () {
        canvas.drawPath(
          greenArc,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(1080, 374),
              const Offset(1842, 852),
              const [green, greenLight],
            ),
        );
      });
    }
  }

  /// Reveals a shape by a pie-slice clip that sweeps clockwise from
  /// [startDeg] by [sweepDeg] × [p] around the dial centre.
  void _sweepReveal(
    Canvas canvas,
    Path shape,
    double startDeg,
    double sweepDeg,
    double p,
    VoidCallback draw,
  ) {
    canvas.save();
    final clip = Path()
      ..moveTo(_arcC.dx, _arcC.dy)
      ..arcTo(
        Rect.fromCircle(center: _arcC, radius: 1400),
        startDeg * math.pi / 180,
        sweepDeg * p * math.pi / 180,
        false,
      )
      ..close();
    canvas.clipPath(clip);
    draw();
    canvas.restore();
  }

  // ── 8. SURF-EYE lettering ─────────────────────────────────────────────────
  static const double _txtTop = 1355, _txtBot = 1527;
  static const double _stroke = 40, _corner = 34;

  void _paintText(Canvas canvas) {
    final phase = _seg(0.78, 0.98, Curves.linear);
    if (phase == 0) return;

    // Letter boxes [x0, x1] laid out across the logo width.
    const letters = <(String, double, double)>[
      ('S', 210, 395),
      ('U', 430, 615),
      ('R', 650, 840),
      ('F', 878, 1040),
      ('-', 1062, 1133),
      ('E', 1155, 1310),
      ('Y', 1345, 1525),
      ('E2', 1560, 1716),
    ];

    final stroke = Paint()
      ..color = navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;

    for (var i = 0; i < letters.length; i++) {
      final (ch, x0, x1) = letters[i];
      final start = i / letters.length * 0.55;
      final lp = Curves.easeOutCubic.transform(
        ((phase - start) / 0.45).clamp(0.0, 1.0),
      );
      if (lp == 0) continue;
      final paths = _letter(ch, x0, x1);
      final total = paths.fold<double>(0, (a, p) => a + _length(p));
      var budget = total * lp;
      for (final path in paths) {
        if (budget <= 0) break;
        final len = _length(path);
        canvas.drawPath(_trimLen(path, math.min(len, budget)), stroke);
        budget -= len;
      }

      // Coloured middle bars of the two E's.
      if (ch == 'E' || ch == 'E2') {
        final bar = _seg(
          0.90 + (ch == 'E2' ? 0.03 : 0),
          0.97 + (ch == 'E2' ? 0.03 : 0),
          Curves.easeOutCubic,
        );
        if (bar > 0) {
          final m = (_txtTop + _txtBot) / 2;
          final xa = x0 + _stroke / 2;
          final xb = x1 - (x1 - x0) * 0.08;
          canvas.drawLine(
            Offset(xa, m),
            Offset(xa + (xb - xa) * bar, m),
            Paint()
              ..color = ch == 'E' ? orange : green
              ..strokeWidth = _stroke * 0.95,
          );
        }
      }
    }
  }

  /// Centre-line paths for each glyph of the geometric SURF-EYE wordmark.
  List<Path> _letter(String ch, double x0, double x1) {
    const c = _stroke / 2;
    final l = x0 + c, r = x1 - c;
    const tp = _txtTop + c, b = _txtBot - c;
    const m = (_txtTop + _txtBot) / 2;
    const rr = _corner;
    const radius = Radius.circular(rr);

    switch (ch) {
      case 'S':
        return [
          Path()
            ..moveTo(r, tp)
            ..lineTo(l + rr, tp)
            ..arcToPoint(Offset(l, tp + rr), radius: radius, clockwise: false)
            ..lineTo(l, m - rr)
            ..arcToPoint(Offset(l + rr, m), radius: radius, clockwise: false)
            ..lineTo(r - rr, m)
            ..arcToPoint(Offset(r, m + rr), radius: radius)
            ..lineTo(r, b - rr)
            ..arcToPoint(Offset(r - rr, b), radius: radius)
            ..lineTo(l, b),
        ];
      case 'U':
        return [
          Path()
            ..moveTo(l, _txtTop)
            ..lineTo(l, b - rr)
            ..arcToPoint(Offset(l + rr, b), radius: radius, clockwise: false)
            ..lineTo(r - rr, b)
            ..arcToPoint(Offset(r, b - rr), radius: radius, clockwise: false)
            ..lineTo(r, _txtTop),
        ];
      case 'R':
        return [
          Path()
            ..moveTo(l, _txtBot)
            ..lineTo(l, tp)
            ..lineTo(r - rr, tp)
            ..arcToPoint(Offset(r, tp + rr), radius: radius)
            ..lineTo(r, m - rr)
            ..arcToPoint(Offset(r - rr, m), radius: radius)
            ..lineTo(l, m),
          Path()
            ..moveTo(l + (r - l) * 0.42, m)
            ..lineTo(x1 - 4, _txtBot),
        ];
      case 'F':
        return [
          Path()
            ..moveTo(x1, tp)
            ..lineTo(l, tp)
            ..lineTo(l, _txtBot),
          Path()
            ..moveTo(l, m)
            ..lineTo(x1 - (x1 - x0) * 0.12, m),
        ];
      case '-':
        return [
          Path()
            ..moveTo(x0, m)
            ..lineTo(x1, m),
        ];
      case 'E':
      case 'E2':
        return [
          Path()
            ..moveTo(x1, tp)
            ..lineTo(l + rr, tp)
            ..arcToPoint(Offset(l, tp + rr), radius: radius, clockwise: false)
            ..lineTo(l, b - rr)
            ..arcToPoint(Offset(l + rr, b), radius: radius, clockwise: false)
            ..lineTo(x1, b),
        ];
      case 'Y':
        final mid = (l + r) / 2;
        return [
          Path()
            ..moveTo(l, _txtTop)
            ..lineTo(l, m - rr)
            ..arcToPoint(Offset(l + rr, m), radius: radius, clockwise: false)
            ..lineTo(r - rr, m)
            ..arcToPoint(Offset(r, m - rr), radius: radius, clockwise: false)
            ..lineTo(r, _txtTop),
          Path()
            ..moveTo(mid, m)
            ..lineTo(mid, _txtBot),
        ];
    }
    return const [];
  }

  // ── path utilities ────────────────────────────────────────────────────────
  static double _length(Path p) =>
      p.computeMetrics().fold(0.0, (a, m) => a + m.length);

  static Path _trim(Path p, double fraction) =>
      _trimLen(p, _length(p) * fraction.clamp(0.0, 1.0));

  static Path _trimLen(Path p, double len) {
    final out = Path();
    var left = len;
    for (final m in p.computeMetrics()) {
      if (left <= 0) break;
      out.addPath(m.extractPath(0, math.min(left, m.length)), Offset.zero);
      left -= m.length;
    }
    return out;
  }

  static void _dashed(
    Canvas canvas,
    Path path,
    double p,
    Paint paint, {
    double dashLen = 16,
    double gapLen = 11,
  }) {
    if (p <= 0) return;
    for (final m in path.computeMetrics()) {
      final end = m.length * p.clamp(0.0, 1.0);
      for (double d = 0; d < end; d += dashLen + gapLen) {
        canvas.drawPath(m.extractPath(d, math.min(d + dashLen, end)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.t != t;
}

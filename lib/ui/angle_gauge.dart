import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';

/// Semicircular 0–180° gauge with the four wettability zones
/// (<10, 10–90, 90–150, ≥150).
class AngleGauge extends StatelessWidget {
  const AngleGauge({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final clamped = value.clamp(0.0, 180.0);
    final caption = SurfFonts.monoStyle(fontSize: 12, color: t.mutedForeground);
    return Semantics(
      label:
          'Penunjuk sudut ${clamped.toStringAsFixed(1)} derajat pada skala 0 sampai 180',
      excludeSemantics: true,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 240 / 140,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: clamped),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => CustomPaint(
                painter: _GaugePainter(
                  value: v,
                  track: t.hairline,
                  needle: t.foreground,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('0°', style: caption),
              Text('90°', style: caption),
              Text('180°', style: caption),
            ],
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.track,
    required this.needle,
  });

  final double value;
  final Color track;
  final Color needle;

  static const _zones = [
    (0.0, 10.0, SurfTokens.water, 1.0),
    (10.0, 90.0, SurfTokens.water, 0.4),
    (90.0, 150.0, SurfTokens.signal, 0.4),
    (150.0, 180.0, SurfTokens.signal, 1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Design units: viewBox 240×140, centre (120,130), radius 100.
    final s = size.width / 240;
    canvas.scale(s);
    const c = Offset(120, 130);
    const r = 100.0;
    final rect = Rect.fromCircle(center: c, radius: r);
    double rad(double d) => d * math.pi / 180;

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;
    canvas.drawArc(rect, math.pi, math.pi, false, stroke..color = track);
    for (final (from, to, color, a) in _zones) {
      canvas.drawArc(
        rect,
        math.pi + rad(from),
        rad(to - from),
        false,
        stroke..color = color.withValues(alpha: a),
      );
    }

    final a = rad(value);
    final tip = Offset(
      c.dx - (r - 8) * math.cos(a),
      c.dy - (r - 8) * math.sin(a),
    );
    canvas.drawLine(
      c,
      tip,
      Paint()
        ..color = needle
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c, 6, Paint()..color = needle);
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.track != track || old.needle != needle;
}

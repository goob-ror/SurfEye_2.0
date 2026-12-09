import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';
import '../data/models.dart';

/// Drop photo with the measured contour on top: dashed baseline, fitted cap,
/// and a θ marker (arc, dashed tangent, value) at each contact point.
///
/// Overlay coordinates are in source-image units (1024×1024) and use the same
/// "cover" mapping as the image, so they stay aligned at any aspect ratio.
class DropOverlay extends StatelessWidget {
  const DropOverlay({
    super.key,
    required this.drop,
    required this.angleL,
    required this.angleR,
    this.aspectRatio = 1,
  });

  final DropImage drop;
  final double angleL;
  final double angleR;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Semantics(
      image: true,
      label:
          'Kontur tetesan: sudut kiri ${angleL.toStringAsFixed(1)} derajat, '
          'sudut kanan ${angleR.toStringAsFixed(1)} derajat',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(SurfTokens.radiusCard),
          child: ColoredBox(
            color: t.surface,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(drop.asset, fit: BoxFit.cover),
                CustomPaint(
                  painter: _OverlayPainter(
                    geometry: drop.geometry,
                    angleL: angleL,
                    angleR: angleR,
                    // Always drawn on a dark photo: fixed light-on-dark ink.
                    foreground: SurfTokens.paper,
                    background: SurfTokens.charcoal,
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

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.geometry,
    required this.angleL,
    required this.angleR,
    required this.foreground,
    required this.background,
  });

  final DropGeometry geometry;
  final double angleL;
  final double angleR;
  final Color foreground;
  final Color background;

  static const _markerRadius = 44.0;
  static const _tangentLength = 150.0;

  @override
  void paint(Canvas canvas, Size size) {
    const src = DropImage.sourceSize;
    final s = math.max(size.width / src, size.height / src);
    canvas.translate((size.width - src * s) / 2, (size.height - src * s) / 2);
    canvas.scale(s);

    final cx = geometry.cx;
    final baseY = geometry.baseY;
    final hw = geometry.halfWidth;

    // Baseline.
    _dashedLine(
      canvas,
      Offset(cx - hw - 90, baseY),
      Offset(cx + hw + 90, baseY),
      Paint()
        ..color = SurfTokens.water
        ..strokeWidth = 4,
      18,
      12,
    );

    // Fitted cap (circular approximation through both contact points).
    final mean = (angleL + angleR) / 2;
    final theta = mean.clamp(1.0, 179.0) * math.pi / 180;
    final radius = hw / math.sin(theta);
    final cap = Path()
      ..moveTo(cx - hw, baseY)
      ..arcToPoint(
        Offset(cx + hw, baseY),
        radius: Radius.circular(radius),
        largeArc: mean > 90,
      )
      ..close();
    canvas.drawPath(
      cap,
      Paint()..color = SurfTokens.water.withValues(alpha: 0.15),
    );
    canvas.drawPath(
      cap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round
        ..color = foreground,
    );

    _marker(canvas, Offset(cx - hw, baseY), -1, angleL);
    _marker(canvas, Offset(cx + hw, baseY), 1, angleR);
  }

  void _marker(Canvas canvas, Offset p, int side, double thetaDeg) {
    final rad = thetaDeg * math.pi / 180;
    // Unit direction of the tangent, pointing into the drop.
    final dir = Offset(-side * math.cos(rad), -math.sin(rad));

    _dashedLine(
      canvas,
      p,
      p + dir * _tangentLength,
      Paint()
        ..color = SurfTokens.signal.withValues(alpha: 0.7)
        ..strokeWidth = 3,
      14,
      10,
    );

    // Angle arc from the baseline (inside the drop) to the tangent.
    canvas.drawArc(
      Rect.fromCircle(center: p, radius: _markerRadius),
      side < 0 ? 0 : math.pi,
      side < 0 ? -rad : rad,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = SurfTokens.signal,
    );

    // Value label just outside the drop, above the baseline, so the two
    // labels never collide over narrow drops. Outlined for contrast.
    final anchor = p + Offset(side * 22.0, -26);
    final text = '${thetaDeg.toStringAsFixed(1)}°';
    TextPainter painter(Paint paint) => TextPainter(
      text: TextSpan(
        text: text,
        style: SurfFonts.monoStyle(
          fontSize: 40,
          fontWeight: FontWeight.w500,
        ).copyWith(foreground: paint),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final outline = painter(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeJoin = StrokeJoin.round
        ..color = background,
    );
    final fill = painter(Paint()..color = foreground);
    final baseline = fill.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    // Left label ends at the anchor, right label starts at it.
    final origin = Offset(
      side < 0 ? anchor.dx - fill.width : anchor.dx,
      anchor.dy - baseline,
    );
    outline.paint(canvas, origin);
    fill.paint(canvas, origin);
  }

  static void _dashedLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Paint paint,
    double dash,
    double gap,
  ) {
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    paint.style = PaintingStyle.stroke;
    for (final ui.PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash + gap) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.angleL != angleL ||
      old.angleR != angleR ||
      old.geometry != geometry ||
      old.foreground != foreground ||
      old.background != background;
}

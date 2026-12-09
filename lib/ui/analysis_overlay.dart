import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';
import '../engine/analysis.dart';
import '../engine/geometry.dart';
import 'captured_image.dart';

/// The user's photo zoomed onto the drop, with the measured contour: dashed
/// baseline, fitted profile, and a θ marker at each contact point.
class AnalysisOverlay extends StatelessWidget {
  const AnalysisOverlay({
    super.key,
    required this.path,
    required this.analysis,
    this.aspectRatio = 4 / 3,
    this.showPoints = false,
  });

  final String path;
  final DropAnalysis analysis;
  final double aspectRatio;

  /// Also draw the edge points used by the fit.
  final bool showPoints;

  /// Part of the analysed image to show: the drop with some room around it.
  static Rect viewRect(DropAnalysis a, double aspect) {
    final pts = [...a.outline, a.contactL, a.contactR];
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final p in pts) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    final bw = math.max(20.0, maxX - minX), bh = math.max(10.0, maxY - minY);
    var w = math.max(bw * 1.6, bh * 2.0 * aspect);
    w = math.min(w, math.max(a.imageWidth.toDouble(), bw));
    final h = w / aspect;
    var left = (minX + maxX) / 2 - w / 2;
    // the drop sits a little below the middle, leaving room for labels
    var top = (minY + maxY) / 2 - h * 0.45;
    if (w <= a.imageWidth) left = left.clamp(0, a.imageWidth - w);
    if (h <= a.imageHeight) top = top.clamp(0, a.imageHeight - h);
    return Rect.fromLTWH(left, top, w, h);
  }

  @override
  Widget build(BuildContext context) {
    final a = analysis;
    return Semantics(
      image: true,
      label:
          'Foto tetesan dengan kontur terukur: sudut kiri '
          '${a.thetaL.toStringAsFixed(1)} derajat, sudut kanan '
          '${a.thetaR.toStringAsFixed(1)} derajat',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(SurfTokens.radiusCard),
          child: ColoredBox(
            color: context.surf.surface,
            child: LayoutBuilder(
              builder: (context, c) {
                final view = viewRect(a, aspectRatio);
                final s = c.maxWidth / view.width;
                return Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned(
                      left: -view.left * s,
                      top: -view.top * s,
                      width: a.imageWidth * s,
                      height: a.imageHeight * s,
                      child: CapturedImage(path: path, fit: BoxFit.fill),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: AnalysisPainter(
                          analysis: a,
                          view: view,
                          scale: s,
                          showPoints: showPoints,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the analysis in screen space for a [view] rect (image px) drawn at
/// [scale] screen px per image px.
class AnalysisPainter extends CustomPainter {
  AnalysisPainter({
    required this.analysis,
    required this.view,
    required this.scale,
    this.showPoints = false,
  });

  final DropAnalysis analysis;
  final Rect view;
  final double scale;
  final bool showPoints;

  Offset _o(Pt p) =>
      Offset((p.x - view.left) * scale, (p.y - view.top) * scale);

  @override
  void paint(Canvas canvas, Size size) {
    final a = analysis;
    final p1 = a.setup.p1, p2 = a.setup.p2;
    final len = (p2 - p1).length;
    final u = len < 1e-9 ? const Pt(1, 0) : (p2 - p1) * (1 / len);
    final n = Pt(u.y, -u.x); // up, into the drop
    final uo = Offset(u.x, u.y), no = Offset(n.x, n.y);

    // Baseline, extended past both contact points.
    final cl = _o(a.contactL), cr = _o(a.contactR);
    final ext = math.max(24.0, (cr - cl).distance * 0.35);
    dashedLine(
      canvas,
      cl - uo * ext,
      cr + uo * ext,
      Paint()
        ..color = SurfTokens.water
        ..strokeWidth = 2,
      8,
      6,
    );

    // Fitted profile.
    final profile = a.ylOutline.length > 2 ? a.ylOutline : a.outline;
    if (profile.length > 1) {
      final path = Path()..moveTo(_o(profile.first).dx, _o(profile.first).dy);
      for (final p in profile.skip(1)) {
        final o = _o(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        Path.from(path)..close(),
        Paint()..color = SurfTokens.water.withValues(alpha: 0.14),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..color = SurfTokens.charcoal.withValues(alpha: 0.55),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = SurfTokens.paper,
      );
    }
    if (showPoints) {
      final dot = Paint()..color = SurfTokens.verified;
      for (final p in a.points) {
        canvas.drawCircle(_o(p), 1.6, dot);
      }
    }

    final arm = (math.min(size.width, size.height) * 0.16).clamp(20.0, 60.0);
    paintAngleMarker(canvas, cl, uo, no, -1, a.thetaL, arm);
    paintAngleMarker(canvas, cr, uo, no, 1, a.thetaR, arm);
  }

  @override
  bool shouldRepaint(AnalysisPainter old) =>
      old.analysis != analysis ||
      old.view != view ||
      old.scale != scale ||
      old.showPoints != showPoints;
}

void dashedLine(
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

/// θ marker at a contact point [p]: dashed tangent, arc from the baseline
/// ([u] along it, [n] its normal towards the drop) and the value label.
/// [side] −1 for the left contact, +1 for the right.
void paintAngleMarker(
  Canvas canvas,
  Offset p,
  Offset u,
  Offset n,
  int side,
  double thetaDeg,
  double arm,
) {
  final rad = thetaDeg * math.pi / 180;
  // along the baseline into the drop, then rotated by θ towards "up"
  final inward = side < 0 ? u : -u;
  final dir = inward * math.cos(rad) + n * math.sin(rad);
  dashedLine(
    canvas,
    p,
    p + dir * (arm * 2.2),
    Paint()
      ..color = SurfTokens.signal.withValues(alpha: 0.8)
      ..strokeWidth = 1.5,
    6,
    4,
  );
  final start = math.atan2(inward.dy, inward.dx);
  // signed turn from the baseline to the tangent (θ ≤ 180°)
  final sweep = math.atan2(
    inward.dx * dir.dy - inward.dy * dir.dx,
    inward.dx * dir.dx + inward.dy * dir.dy,
  );
  final r = arm * 0.55;
  canvas.drawArc(
    Rect.fromCircle(center: p, radius: r),
    start,
    sweep,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = SurfTokens.signal,
  );

  // Value outside the drop, just above the baseline.
  final anchor = p + (side < 0 ? -u : u) * 8 + n * 12;
  final text = '${thetaDeg.toStringAsFixed(1)}°';
  TextPainter painter(Paint paint) => TextPainter(
    text: TextSpan(
      text: text,
      style: SurfFonts.monoStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ).copyWith(foreground: paint),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final outline = painter(
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round
      ..color = SurfTokens.charcoal,
  );
  final fill = painter(Paint()..color = SurfTokens.paper);
  final origin = Offset(
    side < 0 ? anchor.dx - fill.width : anchor.dx,
    anchor.dy - fill.height,
  );
  outline.paint(canvas, origin);
  fill.paint(canvas, origin);
}

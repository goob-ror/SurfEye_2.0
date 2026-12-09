import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';
import '../data/models.dart';

class CompareBar {
  const CompareBar({required this.label, required this.stats});

  final String label;
  final SampleStats stats;
}

/// Bar chart of mean contact angle per sample with ±SD error bars.
/// Philic classes in water blue, phobic in signal orange.
class CompareChart extends StatelessWidget {
  const CompareChart({super.key, required this.bars, this.maxY = 130});

  final List<CompareBar> bars;
  final double maxY;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final summary = bars
        .map(
          (b) =>
              '${b.label} ${b.stats.mean.toStringAsFixed(1)} ± ${b.stats.sd.toStringAsFixed(1)} derajat',
        )
        .join('; ');
    return Semantics(
      label:
          'Diagram batang sudut kontak rata-rata per sampel dengan simpangan baku. $summary',
      excludeSemantics: true,
      child: SizedBox(
        height: 224,
        width: double.infinity,
        child: CustomPaint(
          painter: _ChartPainter(
            bars: bars,
            maxY: maxY,
            grid: t.hairline,
            muted: t.mutedForeground,
            foreground: t.foreground,
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.bars,
    required this.maxY,
    required this.grid,
    required this.muted,
    required this.foreground,
  });

  final List<CompareBar> bars;
  final double maxY;
  final Color grid;
  final Color muted;
  final Color foreground;

  static const _ticks = [0.0, 30.0, 60.0, 90.0, 120.0];

  TextPainter _label(String s) => TextPainter(
    text: TextSpan(
      text: s,
      style: SurfFonts.monoStyle(fontSize: 12, color: muted),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0, top = 16.0, right = 8.0, bottom = 24.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    double y(double v) => plot.bottom - (v / maxY) * plot.height;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final v in _ticks) {
      final yy = y(v);
      canvas.drawLine(Offset(plot.left, yy), Offset(plot.right, yy), gridPaint);
      final tp = _label('${v.toInt()}°');
      tp.paint(canvas, Offset(left - 6 - tp.width, yy - tp.height / 2));
    }

    if (bars.isEmpty) return;
    final slot = plot.width / bars.length;
    final barW = math.min(48.0, slot * 0.6);
    final errPaint = Paint()
      ..color = foreground
      ..strokeWidth = 1.5;

    for (var i = 0; i < bars.length; i++) {
      final b = bars[i];
      final cx = plot.left + slot * (i + 0.5);
      final mean = b.stats.mean.clamp(0.0, maxY);
      final color = Classification.of(b.stats.mean).isPhilic
          ? SurfTokens.water
          : SurfTokens.signal;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(cx - barW / 2, y(mean), cx + barW / 2, plot.bottom),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        ),
        Paint()..color = color,
      );

      // Error bar: mean ± SD with 8 px caps.
      final lo = y((b.stats.mean - b.stats.sd).clamp(0.0, maxY));
      final hi = y((b.stats.mean + b.stats.sd).clamp(0.0, maxY));
      canvas.drawLine(Offset(cx, lo), Offset(cx, hi), errPaint);
      canvas.drawLine(Offset(cx - 4, lo), Offset(cx + 4, lo), errPaint);
      canvas.drawLine(Offset(cx - 4, hi), Offset(cx + 4, hi), errPaint);

      final tp = _label(b.label);
      tp.paint(canvas, Offset(cx - tp.width / 2, plot.bottom + 6));
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.bars != bars ||
      old.grid != grid ||
      old.muted != muted ||
      old.foreground != foreground;
}

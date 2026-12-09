import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../data/format.dart';
import '../../engine/sfe.dart';
import '../../ui/surf_card.dart';

enum SfeMethod {
  owrk('OWRK'),
  vanOss('van Oss');

  const SfeMethod(this.label);
  final String label;
}

/// Surface free energy of one sample from the mean angles of its probe
/// liquids: OWRK (≥ 2 liquids) or van Oss (≥ 3 liquids).
class SfeCard extends StatefulWidget {
  const SfeCard({super.key, required this.sampleId});

  final String sampleId;

  @override
  State<SfeCard> createState() => _SfeCardState();
}

class _SfeCardState extends State<SfeCard> {
  SfeMethod _method = SfeMethod.owrk;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final data = context.repo.liquidAngles(widget.sampleId);
    final mono = SurfFonts.monoStyle(fontSize: 14, color: t.foreground);
    final muted = TextStyle(fontSize: 13, color: t.mutedForeground);

    return SurfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Energi permukaan (SFE)', muted: true),
          const SizedBox(height: 12),
          if (data.isEmpty)
            Text(
              'Ukur sampel ini dengan minimal 2 cairan (diiodometana dan '
              'air) untuk menghitung energi permukaannya. Pilih cairan pada '
              'halaman hasil.',
              style: muted,
            )
          else ...[
            for (final d in data)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(d.liquid.name)),
                    Text('n = ${d.n}', style: muted),
                    const SizedBox(width: 16),
                    Text(
                      '${deg(d.mean)} ± ${d.sd.toStringAsFixed(1)}',
                      style: mono,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final m in SfeMethod.values) ...[
                  FilterPill(
                    label: m.label,
                    selected: m == _method,
                    onTap: () => setState(() => _method = m),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 16),
            _result(context, data),
          ],
        ],
      ),
    );
  }

  Widget _result(BuildContext context, List<LiquidAngle> data) {
    try {
      return switch (_method) {
        SfeMethod.owrk => _owrk(context, owrk(data)),
        SfeMethod.vanOss => _vanOss(context, vanOss(data)),
      };
    } on SfeException catch (e) {
      return StatusLine(ok: false, text: e.message);
    }
  }

  Widget _total(BuildContext context, Est total) {
    final t = context.surf;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: total.value.toStringAsFixed(1)),
          TextSpan(
            text: ' ± ${total.sd.toStringAsFixed(1)} mN/m',
            style: TextStyle(fontSize: 18, color: t.mutedForeground),
          ),
        ],
      ),
      style: SurfFonts.monoStyle(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        color: t.foreground,
      ),
    );
  }

  String _est(Est e) =>
      '${e.value.toStringAsFixed(1)} ± ${e.sd.toStringAsFixed(1)}';

  Widget _owrk(BuildContext context, OwrkResult r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _total(context, r.total),
        const SizedBox(height: 12),
        SpecGrid(
          columns: 2,
          children: [
            SpecTile(label: 'Dispersif', value: _est(r.dispersive)),
            SpecTile(label: 'Polar', value: _est(r.polar)),
          ],
        ),
        if (r.r2 != null) ...[
          const SizedBox(height: 8),
          Text(
            'R² ${r.r2!.toStringAsFixed(3)} (${r.points.length} cairan)',
            style: SurfFonts.monoStyle(
              fontSize: 13,
              color: context.surf.mutedForeground,
            ),
          ),
        ],
        const SizedBox(height: 16),
        OwrkPlot(result: r),
        if (r.warning != null) ...[
          const SizedBox(height: 12),
          StatusLine(ok: false, text: r.warning!),
        ],
      ],
    );
  }

  Widget _vanOss(BuildContext context, VanOssResult r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _total(context, r.total),
        const SizedBox(height: 12),
        SpecGrid(
          columns: 2,
          children: [
            SpecTile(label: 'LW (dispersif)', value: _est(r.lw)),
            SpecTile(label: 'Asam–basa', value: _est(r.acidBase)),
            SpecTile(label: 'Asam (γ⁺)', value: _est(r.acid)),
            SpecTile(label: 'Basa (γ⁻)', value: _est(r.base)),
          ],
        ),
        if (r.warning != null) ...[
          const SizedBox(height: 12),
          StatusLine(ok: false, text: r.warning!),
        ],
      ],
    );
  }
}

/// The OWRK plot: one point per liquid, x = √(γL^p/γL^d),
/// y = γL(1 + cosθ)/(2√γL^d), and the fitted line (slope² = polar part,
/// intercept² = dispersive part).
class OwrkPlot extends StatelessWidget {
  const OwrkPlot({super.key, required this.result});

  final OwrkResult result;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Semantics(
      label:
          'Plot OWRK: ${result.points.length} cairan, kemiringan '
          '${result.slope.toStringAsFixed(2)}, titik potong '
          '${result.intercept.toStringAsFixed(2)}',
      excludeSemantics: true,
      child: SizedBox(
        height: 200,
        width: double.infinity,
        child: CustomPaint(
          painter: _OwrkPainter(
            result: result,
            grid: t.hairline,
            muted: t.mutedForeground,
          ),
        ),
      ),
    );
  }
}

class _OwrkPainter extends CustomPainter {
  _OwrkPainter({required this.result, required this.grid, required this.muted});

  final OwrkResult result;
  final Color grid, muted;

  TextPainter _label(String s, {Color? color}) => TextPainter(
    text: TextSpan(
      text: s,
      style: SurfFonts.monoStyle(fontSize: 11, color: color ?? muted),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const left = 36.0, top = 8.0, right = 8.0, bottom = 22.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    final pts = result.points;
    final xMax = math.max(0.5, pts.map((p) => p.$1).reduce(math.max)) * 1.15;
    final yLine = result.intercept + result.slope * xMax;
    final yMax = math.max(yLine, pts.map((p) => p.$2).reduce(math.max)) * 1.15;
    Offset at(double x, double y) => Offset(
      plot.left + x / xMax * plot.width,
      plot.bottom - y.clamp(0.0, yMax) / yMax * plot.height,
    );

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas
      ..drawLine(plot.bottomLeft, plot.bottomRight, gridPaint)
      ..drawLine(plot.bottomLeft, plot.topLeft, gridPaint);
    for (final f in const [0.5, 1.0]) {
      final yv = yMax / 1.15 * f;
      final o = at(0, yv);
      canvas.drawLine(o, Offset(plot.right, o.dy), gridPaint);
      final tp = _label(yv.toStringAsFixed(0));
      tp.paint(canvas, Offset(left - 4 - tp.width, o.dy - tp.height / 2));
    }
    final xl = _label('√(γp/γd)');
    xl.paint(canvas, Offset(plot.right - xl.width, plot.bottom + 4));

    canvas.drawLine(
      at(0, result.intercept),
      at(xMax, yLine),
      Paint()
        ..color = SurfTokens.water
        ..strokeWidth = 2,
    );
    for (final (x, y, l) in pts) {
      final o = at(x, y);
      canvas.drawCircle(o, 5, Paint()..color = SurfTokens.signal);
      final tp = _label(l.name);
      final dx = o.dx + 8 + tp.width > size.width
          ? o.dx - 8 - tp.width
          : o.dx + 8;
      tp.paint(canvas, Offset(dx, o.dy - tp.height - 2));
    }
  }

  @override
  bool shouldRepaint(_OwrkPainter old) =>
      old.result != result || old.grid != grid || old.muted != muted;
}

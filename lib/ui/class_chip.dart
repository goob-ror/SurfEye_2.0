import 'package:material_ui/material_ui.dart';

import '../app/theme/surf_tokens.dart';
import '../data/models.dart';

/// Wettability chip. Hierarchy comes from fill and icon, not colour alone:
/// super-classes get the heavier treatment and the label always states the
/// class.
class ClassChip extends StatelessWidget {
  const ClassChip(this.classification, {super.key});

  final Classification classification;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    const water = SurfTokens.water;
    const signal = SurfTokens.signal;

    final (border, fill, fg) = switch (classification) {
      Classification.superhydrophilic => (
        water,
        water.withValues(alpha: 0.20),
        t.foreground,
      ),
      Classification.hydrophilic => (
        water.withValues(alpha: 0.50),
        water.withValues(alpha: 0.10),
        t.foreground,
      ),
      Classification.hydrophobic => (
        signal.withValues(alpha: 0.60),
        signal.withValues(alpha: 0.10),
        t.foreground,
      ),
      Classification.superhydrophobic => (signal, signal, t.background),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: fill,
        shape: StadiumBorder(side: BorderSide(color: border)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            classification.isSuper
                ? Icons.water_drop
                : Icons.water_drop_outlined,
            size: 14,
            color: fg,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              classification.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

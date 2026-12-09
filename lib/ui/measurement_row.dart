import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/router.dart';
import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';
import '../data/app_data.dart';
import '../data/format.dart';
import '../data/mock_data.dart';
import 'captured_image.dart';
import '../data/models.dart';
import 'class_chip.dart';
import 'surf_card.dart';

/// Rounded square thumbnail of a drop photo.
class DropThumb extends StatelessWidget {
  const DropThumb(this.drop, {super.key, this.size = 56});

  final DropImage drop;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(SurfTokens.radiusChip),
      child: ColoredBox(
        color: context.surf.background,
        child: Image.asset(
          drop.asset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * dpr).round(),
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Icon square used where there is no photo yet.
class PlaceholderThumb extends StatelessWidget {
  const PlaceholderThumb({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: SurfTokens.water.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(SurfTokens.radiusChip),
      ),
      child: Icon(
        Icons.water_drop_outlined,
        color: t.accentText,
        size: size * 0.45,
      ),
    );
  }
}

/// Thumbnail of a measurement: the cached SQLite thumbnail if there is one,
/// otherwise the sample's bundled demo photo.
class MeasurementThumb extends StatelessWidget {
  const MeasurementThumb(this.measurement, {super.key, this.size = 56});

  final Measurement measurement;
  final double size;

  @override
  Widget build(BuildContext context) {
    final thumb = measurement.thumbnail;
    if (thumb == null) {
      if (measurement.isDemo) {
        return DropThumb(demoDrop(measurement.sampleId), size: size);
      }
      return PlaceholderThumb(size: size);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(SurfTokens.radiusChip),
      // older records were saved in colour
      child: ColorFiltered(
        colorFilter: grayscaleFilter,
        child: Image.memory(
          thumb,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// List row for one measurement; opens its results.
class MeasurementRow extends StatelessWidget {
  const MeasurementRow(this.measurement, {super.key});

  final Measurement measurement;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final m = measurement;
    final sampleName = context.samples.nameOf(m.sampleId);
    return SurfCard(
      padding: const EdgeInsets.all(12),
      onTap: () => context.push(Routes.results(m.id)),
      child: Row(
        children: [
          MeasurementThumb(m),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sampleName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${m.id} · ${formatCapturedAt(m.capturedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SurfFonts.monoStyle(
                    fontSize: 12,
                    color: t.mutedForeground,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (m.isWater)
                      ClassChip(m.classification)
                    else
                      Text(
                        m.liquid.name,
                        style: TextStyle(
                          fontSize: 12,
                          color: t.mutedForeground,
                        ),
                      ),
                    if (m.needsReview) const ReviewFlag(),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            deg(m.angle),
            style: SurfFonts.monoStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: t.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Perlu ditinjau" inline flag.
class ReviewFlag extends StatelessWidget {
  const ReviewFlag({super.key});

  @override
  Widget build(BuildContext context) {
    return const StatusLine(ok: false, text: 'Perlu ditinjau', size: 12);
  }
}

/// "Urutkan: Dekat rata-rata | Terbaru" — the saved list order.
class OrderToggle extends StatelessWidget {
  const OrderToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final order = context.appData.resultOrder;
    return Semantics(
      container: true,
      label: 'Urutan daftar',
      child: Row(
        children: [
          Text(
            'Urutkan',
            style: TextStyle(fontSize: 13, color: t.mutedForeground),
          ),
          const SizedBox(width: 8),
          for (final o in ResultOrder.values) ...[
            FilterPill(
              label: o.label,
              selected: order.value == o,
              onTap: () => order.value = o,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

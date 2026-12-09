import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/screen_rotation.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/format.dart';
import '../../data/app_data.dart';
import '../../data/models.dart';
import '../../ui/class_chip.dart';
import '../measure/capture.dart';
import '../../ui/measurement_image.dart';
import '../../ui/measurement_row.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final measurements = context.repo.items;
    final latest = measurements.firstOrNull;

    return ScreenBody(
      gap: 24,
      children: [
        ScreenHeader(
          eyebrow: formatLongDate(DateTime.now()),
          title: 'Beranda',
          action: const RotationButton(),
        ),
        if (latest != null)
          _LatestCard(latest: latest)
        else
          const EmptyState(
            icon: Icons.water_drop_outlined,
            title: 'Belum ada pengukuran',
            message: 'Ambil foto atau unggah gambar tetesan untuk memulai.',
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BigButton(
              label: 'Ukur sudut kontak',
              icon: Icons.photo_camera_outlined,
              onPressed: () => context.push(Routes.camera),
            ),
            const SizedBox(height: 8),
            BigButton(
              label: 'Unggah gambar',
              icon: Icons.photo_library_outlined,
              outlined: true,
              onPressed: () => pickAndAnalyze(context, CaptureSource.gallery),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              'Terbaru',
              trailing: TextButton(
                style: TextButton.styleFrom(foregroundColor: t.accentText),
                onPressed: () => context.go(Routes.history),
                child: Text(
                  'Semua riwayat',
                  style: TextStyle(
                    decoration: TextDecoration.underline,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final m in measurements.take(3)) ...[
              MeasurementRow(m),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ],
    );
  }
}

class _LatestCard extends StatelessWidget {
  const _LatestCard({required this.latest});

  final Measurement latest;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final sampleName = context.samples.nameOf(latest.sampleId);
    return SurfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Pengukuran terakhir',
            muted: true,
            trailing: latest.isWater
                ? ClassChip(latest.classification)
                : Text(
                    latest.liquid.name,
                    style: TextStyle(fontSize: 14, color: t.mutedForeground),
                  ),
          ),
          const SizedBox(height: 16),
          MeasurementImage(measurement: latest, aspectRatio: 4 / 3),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deg(latest.angle),
                      style: SurfFonts.monoStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w600,
                        color: t.foreground,
                      ),
                    ),
                    Text(
                      '$sampleName · ± ${deg(latest.uncertainty)}',
                      style: TextStyle(fontSize: 14, color: t.mutedForeground),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: () => context.push(Routes.results(latest.id)),
                child: const Text('Lihat detail'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Rotate button: follow the sensor, or lock the app upright or upside down
/// (for a phone mounted upside down on the rig).
class RotationButton extends StatelessWidget {
  const RotationButton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return ValueListenableBuilder(
      valueListenable: screenRotation,
      builder: (context, current, _) => PopupMenuButton<ScreenRotation>(
        tooltip: 'Rotasi layar: ${current.label}',
        icon: Icon(switch (current) {
          ScreenRotation.auto => Icons.screen_rotation,
          ScreenRotation.upright => Icons.stay_current_portrait,
          ScreenRotation.upsideDown => Icons.screen_rotation_alt,
        }),
        color: t.surfaceRaised,
        initialValue: current,
        onSelected: (mode) => context.appData.setScreenRotation(mode),
        itemBuilder: (context) => [
          for (final mode in ScreenRotation.values)
            CheckedPopupMenuItem(
              value: mode,
              checked: mode == current,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(mode.label),
                  Text(
                    mode.description,
                    style: TextStyle(fontSize: 12, color: t.mutedForeground),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

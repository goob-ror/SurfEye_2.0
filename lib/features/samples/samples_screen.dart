import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import 'sample_editor.dart';
import '../../ui/measurement_row.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';

class SamplesScreen extends StatelessWidget {
  const SamplesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final samples = context.samples.items;
    return ScreenBody(
      children: [
        ScreenHeader(
          eyebrow: '${samples.length} sampel',
          title: 'Sampel',
          action: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => context.push(Routes.compare),
            child: const Text('Bandingkan'),
          ),
        ),
        BigButton(
          label: 'Tambah sampel',
          icon: Icons.add,
          outlined: samples.isNotEmpty,
          onPressed: () async {
            final s = await showSampleEditor(context);
            if (s != null && context.mounted) {
              context.push(Routes.sample(s.id));
            }
          },
        ),
        if (samples.isEmpty)
          const EmptyState(
            icon: Icons.science_outlined,
            title: 'Belum ada sampel',
            message:
                'Tambahkan material yang Anda uji, mis. Kaca, Aluminium, '
                'Teflon atau Akrilik.',
          ),
        Column(
          children: [
            for (final s in samples) ...[
              Builder(
                builder: (context) {
                  final repo = context.repo;
                  final stats = repo.statsFor(s.id);
                  final ref = s.reference;
                  final inRange = ref?.contains(stats.mean);
                  final rows = repo.forSample(s.id);
                  return SurfCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => context.push(Routes.sample(s.id)),
                    child: Row(
                      children: [
                        rows.isEmpty
                            ? const PlaceholderThumb(size: 64)
                            : MeasurementThumb(rows.first, size: 64),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (s.notes.isNotEmpty)
                                Text(
                                  s.notes,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.mutedForeground,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              if (stats.n == 0)
                                Text(
                                  ref == null
                                      ? 'Belum ada pengukuran'
                                      : 'Belum ada pengukuran · referensi ${ref.label}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.mutedForeground,
                                  ),
                                )
                              else ...[
                                Text(
                                  '${stats.mean.toStringAsFixed(1)}° ± ${stats.sd.toStringAsFixed(1)} · n ${stats.n}',
                                  style: SurfFonts.monoStyle(
                                    fontSize: 14,
                                    color: t.foreground,
                                  ),
                                ),
                                if (inRange != null) ...[
                                  const SizedBox(height: 2),
                                  StatusLine(
                                    ok: inRange,
                                    size: 12,
                                    text:
                                        'Referensi ${ref!.label} · ${inRange ? 'sesuai' : 'di luar'}',
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: t.mutedForeground),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ],
    );
  }
}

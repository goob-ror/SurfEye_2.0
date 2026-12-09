import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/format.dart';
import '../../data/app_data.dart';
import 'sample_editor.dart';
import 'sfe_card.dart';
import '../../ui/angle_gauge.dart';
import '../../ui/measurement_row.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';

class SampleDetailScreen extends StatelessWidget {
  const SampleDetailScreen({super.key, required this.sampleId});

  final String sampleId;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final sample = context.samples.byId(sampleId);
    if (sample == null) {
      return const Scaffold(
        body: ScreenBody(
          children: [
            ScreenHeader(
              eyebrow: 'Sampel',
              title: 'Tidak ditemukan',
              showBack: true,
            ),
            EmptyState(
              icon: Icons.search_off,
              title: 'Sampel tidak ditemukan',
              message: 'Sampel ini mungkin sudah dihapus.',
            ),
          ],
        ),
      );
    }
    final repo = context.repo;
    final stats = repo.statsFor(sample.id);
    final rows = repo.sorted(
      repo.forSample(sample.id),
      context.appData.resultOrder.value,
    );
    final ref = sample.reference;
    final inRange = ref?.contains(stats.mean);

    return Scaffold(
      body: ScreenBody(
        children: [
          ScreenHeader(
            eyebrow: sample.notes.isEmpty ? 'Sampel' : sample.notes,
            title: sample.name,
            showBack: true,
            action: PopupMenuButton<String>(
              tooltip: 'Opsi sampel',
              icon: Icon(Icons.more_vert, color: t.foreground),
              onSelected: (v) async {
                if (v == 'edit') {
                  await showSampleEditor(context, existing: sample);
                } else if (await confirmDeleteSample(context, sample) &&
                    context.mounted) {
                  context.canPop() ? context.pop() : context.go(Routes.samples);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Ubah sampel')),
                PopupMenuItem(value: 'delete', child: Text('Hapus sampel')),
              ],
            ),
          ),
          if (stats.n > 0)
            SurfCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionTitle(
                    'Rata-rata sudut air',
                    muted: true,
                    trailing: Text(
                      'n = ${stats.n}',
                      style: SurfFonts.monoStyle(
                        fontSize: 14,
                        color: t.mutedForeground,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${deg(stats.mean)} '),
                        TextSpan(
                          text: '± ${stats.sd.toStringAsFixed(1)}',
                          style: TextStyle(
                            fontSize: 20,
                            color: t.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                    style: SurfFonts.monoStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w600,
                      color: t.foreground,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AngleGauge(value: stats.mean),
                  const SizedBox(height: 16),
                  SpecGrid(
                    columns: 3,
                    children: [
                      SpecTile(
                        label: 'Min',
                        value: deg(stats.min),
                        centered: true,
                        filled: false,
                      ),
                      SpecTile(
                        label: 'Maks',
                        value: deg(stats.max),
                        centered: true,
                        filled: false,
                      ),
                      SpecTile(
                        label: 'Referensi',
                        value: ref?.label ?? '—',
                        centered: true,
                        filled: false,
                      ),
                    ],
                  ),
                  if (inRange != null) ...[
                    const SizedBox(height: 16),
                    StatusLine(
                      ok: inRange,
                      text: inRange
                          ? 'Rata-rata berada dalam rentang referensi.'
                          : 'Rata-rata berada di luar rentang referensi.',
                    ),
                  ],
                ],
              ),
            ),
          SfeCard(sampleId: sample.id),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Pengukuran'),
              const SizedBox(height: 12),
              if (rows.length > 1) ...[
                const OrderToggle(),
                const SizedBox(height: 12),
              ],
              if (rows.isEmpty)
                const EmptyState(
                  icon: Icons.science_outlined,
                  title: 'Belum ada pengukuran',
                  message: 'Ukur sampel ini untuk melihat statistiknya.',
                ),
              for (final m in rows) ...[
                MeasurementRow(m),
                const SizedBox(height: 8),
              ],
            ],
          ),
          BigButton(
            label: 'Ukur sampel ini',
            icon: Icons.photo_camera_outlined,
            onPressed: () {
              context.appData.rememberSample(sample.id);
              context.push(Routes.camera);
            },
          ),
        ],
      ),
    );
  }
}

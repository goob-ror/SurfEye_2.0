import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../data/models.dart';
import '../../ui/class_chip.dart';
import '../../ui/compare_chart.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';

class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final repo = context.repo;
    final samples = context.samples.items;
    final stats = {for (final s in samples) s.id: repo.statsFor(s.id)};
    final withData = [
      for (final s in samples)
        if (stats[s.id]!.n > 0) s,
    ];

    return Scaffold(
      body: ScreenBody(
        children: [
          const ScreenHeader(
            eyebrow: 'Rata-rata ± simpangan baku',
            title: 'Perbandingan',
            showBack: true,
          ),
          SurfCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Sudut kontak air per sampel', muted: true),
                const SizedBox(height: 12),
                CompareChart(
                  bars: [
                    for (final s in withData)
                      CompareBar(label: s.name, stats: stats[s.id]!),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Ringkasan'),
              const SizedBox(height: 12),
              SurfCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, s) in withData.indexed) ...[
                      if (i > 0) const Divider(),
                      _SummaryRow(sample: s, stats: stats[s.id]!, t: t),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.sample,
    required this.stats,
    required this.t,
  });

  final Sample sample;
  final SampleStats stats;
  final SurfTokens t;

  @override
  Widget build(BuildContext context) {
    final ref = sample.reference;
    final inRange = ref?.contains(stats.mean);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sample.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                ClassChip(Classification.of(stats.mean)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${stats.mean.toStringAsFixed(1)}° ± ${stats.sd.toStringAsFixed(1)}',
                style: SurfFonts.monoStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: t.foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'n = ${stats.n}',
                style: TextStyle(fontSize: 12, color: t.mutedForeground),
              ),
              if (inRange != null)
                StatusLine(
                  ok: inRange,
                  size: 12,
                  text: inRange ? 'dalam referensi' : 'di luar referensi',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

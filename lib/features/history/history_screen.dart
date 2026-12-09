import 'package:material_ui/material_ui.dart';

import '../../data/app_data.dart';
import '../../ui/measurement_row.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  /// null = all samples.
  String? _filter;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final measurements = repo.items;
    final samples = context.samples.items;
    // a deleted sample's filter falls back to "all"
    final filter = samples.any((s) => s.id == _filter) ? _filter : null;
    final visible = repo.sorted(
      filter == null
          ? measurements
          : measurements.where((m) => m.sampleId == filter).toList(),
      context.appData.resultOrder.value,
    );
    final filters = <(String?, String)>[
      (null, 'Semua'),
      for (final s in samples) (s.id, s.name),
    ];

    return ScreenBody(
      children: [
        ScreenHeader(
          eyebrow: '${measurements.length} pengukuran',
          title: 'Riwayat',
        ),
        Semantics(
          label: 'Filter sampel',
          container: true,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final (id, label) in filters) ...[
                  FilterPill(
                    label: label,
                    selected: filter == id,
                    onTap: () => setState(() => _filter = id),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        if (measurements.isNotEmpty) const OrderToggle(),
        if (visible.isEmpty)
          const EmptyState(
            icon: Icons.history,
            title: 'Belum ada pengukuran',
            message: 'Hasil yang disimpan akan muncul di sini.',
          ),
        Column(
          children: [
            for (final m in visible) ...[
              MeasurementRow(m),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ],
    );
  }
}

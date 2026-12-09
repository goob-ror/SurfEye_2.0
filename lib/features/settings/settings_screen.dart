import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';
import 'iot_section.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _themes = [
    (ThemeMode.system, 'Sistem', Icons.brightness_auto_outlined),
    (ThemeMode.light, 'Terang', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Gelap', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final muted = TextStyle(fontSize: 14, color: t.mutedForeground);

    return ScreenBody(
      children: [
        const ScreenHeader(eyebrow: 'Preferensi', title: 'Pengaturan'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Tema', muted: true),
            const SizedBox(height: 12),
            ValueListenableBuilder(
              valueListenable: themeMode,
              builder: (context, mode, _) => Row(
                children: [
                  for (final (i, (m, label, icon)) in _themes.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceTile(
                        label: label,
                        icon: icon,
                        selected: mode == m,
                        onTap: () => themeMode.value = m,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Sistem mengikuti pengaturan terang/gelap perangkat.',
              style: muted,
            ),
          ],
        ),
        const IotSection(),
        const _StorageSection(),
      ],
    );
  }
}

/// Storage overview and clean-up: per age group or everything.
class _StorageSection extends StatelessWidget {
  const _StorageSection();

  Future<void> _confirmAndDelete(
    BuildContext context, {
    required String title,
    required String body,
    required Future<int> Function() delete,
  }) async {
    final t = context.surf;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: t.surfaceRaised,
        icon: const Icon(Icons.delete_outline, color: SurfTokens.signal),
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final n = await delete();
    showSurfSnack(messenger, '$n pengukuran dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final repo = context.repo;
    final usage = repo.usageByAge();
    final total = repo.items.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Penyimpanan', muted: true),
        const SizedBox(height: 12),
        SurfCard(
          child: Row(
            children: [
              const Icon(Icons.storage_outlined, color: SurfTokens.water),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Data analisis & foto',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: t.foreground,
                  ),
                ),
              ),
              Text(
                '$total · ${formatBytes(repo.totalBytes)}',
                style: SurfFonts.monoStyle(
                  fontSize: 14,
                  color: t.mutedForeground,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Hapus data lama',
          style: TextStyle(fontSize: 14, color: t.mutedForeground),
        ),
        const SizedBox(height: 8),
        SurfCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, b) in AgeBucket.values.indexed) ...[
                if (i > 0) const Divider(),
                _BucketRow(
                  bucket: b,
                  usage: usage[b]!,
                  onDelete: () => _confirmAndDelete(
                    context,
                    title: 'Hapus ${usage[b]!.count} pengukuran?',
                    body:
                        'Data analisis dan foto dari kelompok "${b.label}" '
                        '(${b.range}) akan dihapus permanen dari perangkat '
                        'ini. Tindakan ini tidak bisa dibatalkan.',
                    delete: () => context.appData.measurements.deleteBucket(b),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: t.warningText,
            side: BorderSide(
              color: total == 0
                  ? t.hairline
                  : SurfTokens.signal.withValues(alpha: 0.6),
            ),
          ),
          onPressed: total == 0
              ? null
              : () => _confirmAndDelete(
                  context,
                  title: 'Hapus semua data analisis?',
                  body:
                      'Semua $total pengukuran beserta fotonya akan dihapus '
                      'permanen dari perangkat ini. Tindakan ini tidak bisa '
                      'dibatalkan.',
                  delete: context.appData.measurements.deleteAll,
                ),
          icon: const Icon(Icons.delete_sweep_outlined),
          label: const Text('Hapus semua data analisis'),
        ),
        const SizedBox(height: 16),
        Text(
          'Data contoh dari desain awal ikut tersimpan dan bisa dihapus '
          'dengan cara yang sama. Tema tersimpan otomatis.',
          style: TextStyle(fontSize: 12, height: 1.6, color: t.mutedForeground),
        ),
      ],
    );
  }
}

class _BucketRow extends StatelessWidget {
  const _BucketRow({
    required this.bucket,
    required this.usage,
    required this.onDelete,
  });

  final AgeBucket bucket;
  final BucketUsage usage;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final empty = usage.count == 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bucket.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: empty ? t.mutedForeground : t.foreground,
                  ),
                ),
                Text(
                  bucket.range,
                  style: TextStyle(fontSize: 12, color: t.mutedForeground),
                ),
              ],
            ),
          ),
          Text(
            empty ? 'kosong' : '${usage.count} · ${formatBytes(usage.bytes)}',
            style: SurfFonts.monoStyle(fontSize: 13, color: t.mutedForeground),
          ),
          IconButton(
            tooltip: 'Hapus ${bucket.label}',
            onPressed: empty ? null : onDelete,
            color: SurfTokens.signal,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}

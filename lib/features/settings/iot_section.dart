import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../ui/surf_card.dart';

/// Placeholder for the planned rig automation: the phone will drive the
/// syringe dropper, the lighting and the cameras (phone camera or the
/// external lens) over IoT. Nothing here is wired yet, so every control is
/// shown disabled with its planned default.
class IotSection extends StatelessWidget {
  const IotSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Otomasi IoT',
          muted: true,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: SurfTokens.water.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(SurfTokens.radiusChip),
            ),
            child: const Text(
              'Segera hadir',
              style: TextStyle(fontSize: 12, color: SurfTokens.water),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SurfCard(
          child: Row(
            children: [
              Icon(Icons.sensors_off_outlined, color: t.mutedForeground),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Perangkat SurfEye',
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: t.foreground,
                      ),
                    ),
                    Text(
                      'Belum terhubung',
                      style: TextStyle(fontSize: 12, color: t.mutedForeground),
                    ),
                  ],
                ),
              ),
              const OutlinedButton(onPressed: null, child: Text('Hubungkan')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const _Group(
          icon: Icons.vaccines_outlined,
          title: 'Penetes (syringe)',
          children: [
            _SliderRow(
              label: 'Ukuran droplet',
              value: 5,
              min: 1,
              max: 10,
              unit: 'µL',
            ),
            _SliderRow(
              label: 'Kekuatan dorongan',
              value: 50,
              min: 0,
              max: 100,
              unit: '%',
            ),
            _SwitchRow(label: 'Foto otomatis setelah menetes', value: true),
          ],
        ),
        const SizedBox(height: 12),
        const _Group(
          icon: Icons.light_mode_outlined,
          title: 'Pencahayaan',
          children: [
            _SwitchRow(label: 'Pencahayaan otomatis', value: true),
            _SliderRow(
              label: 'Kecerahan',
              value: 70,
              min: 0,
              max: 100,
              unit: '%',
            ),
          ],
        ),
        const SizedBox(height: 12),
        const _Group(
          icon: Icons.camera_outlined,
          title: 'Kamera',
          children: [
            _ChoiceRow(
              label: 'Sumber kamera',
              options: ['Kamera ponsel', 'Lensa eksternal'],
              selected: 0,
            ),
            _SwitchRow(label: 'Fokus otomatis', value: true),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Pratinjau: penetes, lampu, dan kamera (ponsel atau lensa '
          'eksternal) akan dikendalikan dari ponsel melalui IoT. Pengaturan '
          'ini belum aktif.',
          style: TextStyle(fontSize: 12, height: 1.6, color: t.mutedForeground),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return SurfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: t.mutedForeground),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: t.foreground,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
  });

  final String label;
  final double value, min, max;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(label, style: TextStyle(color: t.mutedForeground)),
            ),
            Text(
              '${value.toStringAsFixed(0)} $unit',
              style: SurfFonts.monoStyle(
                fontSize: 13,
                color: t.mutedForeground,
              ),
            ),
          ],
        ),
        Slider(value: value, min: min, max: max, onChanged: null),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.label, required this.value});

  final String label;
  final bool value;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: t.mutedForeground)),
        ),
        Switch(value: value, onChanged: null),
      ],
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.options,
    required this.selected,
  });

  final String label;
  final List<String> options;
  final int selected;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Text(label, style: TextStyle(color: t.mutedForeground)),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: [
            for (final (i, o) in options.indexed)
              ButtonSegment(value: i, label: Text(o)),
          ],
          selected: {selected},
          onSelectionChanged: null,
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

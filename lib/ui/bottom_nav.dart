import 'package:material_ui/material_ui.dart';

import '../app/theme/surf_tokens.dart';

/// Bottom navigation from the v0 design: four destinations with a raised,
/// orange camera button in the centre ("Ukur sudut kontak").
class SurfBottomNav extends StatelessWidget {
  const SurfBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onCamera,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCamera;

  static const _items = [
    (Icons.home_outlined, Icons.home, 'Beranda'),
    (Icons.history, Icons.history, 'Riwayat'),
    (Icons.science_outlined, Icons.science, 'Sampel'),
    (Icons.settings_outlined, Icons.settings, 'Pengaturan'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    Widget item(int i) {
      final (icon, activeIcon, label) = _items[i];
      final active = i == currentIndex;
      final color = active ? t.accentText : t.mutedForeground;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(SurfTokens.radiusChip),
            onTap: () => onSelect(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: active
                          ? SurfTokens.water.withValues(alpha: 0.15)
                          : Colors.transparent,
                    ),
                    child: Icon(
                      active ? activeIcon : icon,
                      size: 22,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.hairline)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + bottomInset),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            item(0),
            item(1),
            Expanded(
              // heightFactor 1: size to the button, don't stretch the nav bar.
              child: Align(
                heightFactor: 1,
                child: Transform.translate(
                  offset: const Offset(0, -18),
                  child: Semantics(
                    button: true,
                    label: 'Ukur sudut kontak',
                    child: Material(
                      color: SurfTokens.verified,
                      shape: CircleBorder(
                        side: BorderSide(color: t.surface, width: 4),
                      ),
                      elevation: 6,
                      shadowColor: Colors.black26,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onCamera,
                        child: const SizedBox(
                          width: 60,
                          height: 60,
                          child: Icon(
                            Icons.photo_camera_outlined,
                            color: SurfTokens.paper,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            item(2),
            item(3),
          ],
        ),
      ),
    );
  }
}

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';

/// v0 `ScreenHeader`: mono eyebrow line above a semibold title, optional back
/// button and trailing action.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.showBack = false,
    this.onBack,
    this.action,
  });

  final String eyebrow;
  final String title;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Row(
      children: [
        if (showBack || onBack != null)
          IconButton(
            tooltip: 'Kembali',
            onPressed: onBack ?? () => context.canPop() ? context.pop() : null,
            icon: const Icon(Icons.chevron_left),
            color: t.foreground,
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SurfFonts.monoStyle(
                  fontSize: 12,
                  color: t.mutedForeground,
                ),
              ),
              const SizedBox(height: 2),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
        ),
        ?action,
      ],
    );
  }
}

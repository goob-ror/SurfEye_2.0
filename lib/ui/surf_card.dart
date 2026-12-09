import 'package:material_ui/material_ui.dart';

import '../app/theme/app_theme.dart';
import '../app/theme/surf_tokens.dart';

/// v0 card: `rounded-card border border-hairline bg-surface`, optionally
/// tappable (`hover:bg-surface-raised`).
class SurfCard extends StatelessWidget {
  const SurfCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = SurfTokens.radiusCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Material(
      color: color ?? t.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: borderColor ?? t.hairline),
      ),
      child: InkWell(
        onTap: onTap,
        hoverColor: t.surfaceRaised,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Section heading: `text-base font-semibold`, or the muted small variant.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.muted = false, this.trailing});

  final String text;
  final bool muted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final title = Semantics(
      header: true,
      child: Text(
        text,
        style: muted
            ? TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.mutedForeground,
              )
            : TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: t.foreground,
              ),
      ),
    );
    if (trailing == null) return title;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: title),
        trailing!,
      ],
    );
  }
}

/// Label/value tile (v0 `Spec` and `Stat`).
class SpecTile extends StatelessWidget {
  const SpecTile({
    super.key,
    required this.label,
    required this.value,
    this.centered = false,
    this.filled = true,
    this.valueColor,
  });

  final String label;
  final String value;

  /// e.g. green/orange for a pass/warn reading.
  final Color? valueColor;
  final bool centered;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.all(centered ? 8 : 12),
        decoration: BoxDecoration(
          color: filled ? t.surface : null,
          borderRadius: BorderRadius.circular(SurfTokens.radiusChip),
          border: Border.all(color: t.hairline),
        ),
        child: Column(
          crossAxisAlignment: centered
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: t.mutedForeground),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SurfFonts.monoStyle(
                fontSize: 14,
                color: valueColor ?? t.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-column grid of [SpecTile]s with v0 `gap-3`.
class SpecGrid extends StatelessWidget {
  const SpecGrid({super.key, required this.children, this.columns = 2});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    const gap = 12.0;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final cells = <Widget>[];
      for (var c = 0; c < columns; c++) {
        if (c > 0) cells.add(const SizedBox(width: gap));
        final idx = i + c;
        cells.add(
          Expanded(
            child: idx < children.length ? children[idx] : const SizedBox(),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cells,
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

/// Pill toggle used for filters (`aria-pressed` buttons in v0).
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? SurfTokens.water.withValues(alpha: 0.15) : t.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? SurfTokens.water : t.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? t.accentText : t.foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrolling page body shared by all v0 screens: `px-5 pt-2 pb-6` + gap.
class ScreenBody extends StatelessWidget {
  const ScreenBody({super.key, required this.children, this.gap = 20});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final spaced = <Widget>[];
    for (final c in children) {
      if (spaced.isNotEmpty) spaced.add(SizedBox(height: gap));
      spaced.add(c);
    }
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: spaced,
      ),
    );
  }
}

/// Full-width large button (v0 `size="lg" className="h-12 w-full"`).
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
        Text(label),
      ],
    );
    const size = Size.fromHeight(48);
    return outlined
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(minimumSize: size),
            child: child,
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(minimumSize: size),
            child: child,
          );
  }
}

/// Selectable card (single choice). Blue marks the selection.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final fg = selected ? t.accentText : t.foreground;
    return Semantics(
      button: true,
      selected: selected,
      child: SurfCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        color: selected ? SurfTokens.water.withValues(alpha: 0.12) : null,
        borderColor: selected ? SurfTokens.water : null,
        onTap: onTap,
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: fg,
                ),
              ),
            ),
            // With an icon the tile is compact: colour + border mark it.
            if (selected && icon == null)
              const Icon(Icons.check_circle, size: 16, color: SurfTokens.water),
          ],
        ),
      ),
    );
  }
}

/// Pass / warn status line (green check or orange warning).
class StatusLine extends StatelessWidget {
  const StatusLine({
    super.key,
    required this.ok,
    required this.text,
    this.size = 14,
  });

  final bool ok;
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? Icons.check_circle_outline : Icons.warning_amber_rounded,
          size: size + 2,
          color: ok ? SurfTokens.verified : SurfTokens.signal,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: size,
              color: ok ? t.successText : t.warningText,
            ),
          ),
        ),
      ],
    );
  }
}

/// Snackbar with a green check (success) or a blue info icon.
void showSurfSnack(
  ScaffoldMessengerState messenger,
  String text, {
  bool success = true,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              success ? Icons.check_circle : Icons.info_outline,
              size: 18,
              color: success ? SurfTokens.verified : SurfTokens.water,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
}

/// Friendly placeholder for an empty list.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return SurfCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        children: [
          Icon(icon, size: 32, color: SurfTokens.water),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: t.mutedForeground),
          ),
        ],
      ),
    );
  }
}

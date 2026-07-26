import 'package:flutter/material.dart';

import '../app_spacing.dart';

enum AppToggleGroupSize { compact, medium, large }

class AppToggleOption<T> {
  const AppToggleOption({required this.value, this.label, this.icon});

  final T value;
  final String? label;
  final IconData? icon;
}

/// Pill group estilo Shadcn (borda + radius, sem o "track" do `SegmentedButton`
/// M3) para seleção única entre opções nomeadas. Substitui
/// `AppSegmentedButton<T>` (ver knowledge/concepts/design_system.md, grilling
/// 2026-07-16). API declarativa tipada `<T>`, tokens de `AppSpacing`. É só
/// *select* — navegação (tabs) vive na categoria `navigation`.
class AppToggleGroup<T> extends StatelessWidget {
  const AppToggleGroup({
    super.key,
    required this.value,
    required this.onChanged,
    required this.options,
    this.size = AppToggleGroupSize.medium,
    this.allowEmpty = false,
  });

  final T value;
  final ValueChanged<T> onChanged;
  final List<AppToggleOption<T>> options;
  final AppToggleGroupSize size;
  final bool allowEmpty;

  double _verticalPadding(AppToggleGroupSize size, AppSpacing spacing) {
    switch (size) {
      case AppToggleGroupSize.compact:
        return spacing.xs;
      case AppToggleGroupSize.medium:
        return spacing.sm;
      case AppToggleGroupSize.large:
        return spacing.md;
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final radius = Radius.circular(spacing.radius);
    final padV = _verticalPadding(size, spacing);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) SizedBox(width: spacing.xs),
          _AppTogglePill(
            option: options[i],
            selected: options[i].value == value,
            radius: radius,
            padV: padV,
            padH: spacing.md,
            gap: spacing.xs,
            allowEmpty: allowEmpty,
            onChanged: onChanged,
            colorScheme: cs,
            textTheme: theme.textTheme,
          ),
        ],
      ],
    );
  }
}

class _AppTogglePill<T> extends StatelessWidget {
  const _AppTogglePill({
    required this.option,
    required this.selected,
    required this.radius,
    required this.padV,
    required this.padH,
    required this.gap,
    required this.allowEmpty,
    required this.onChanged,
    required this.colorScheme,
    required this.textTheme,
  });

  final AppToggleOption<T> option;
  final bool selected;
  final Radius radius;
  final double padV;
  final double padH;
  final double gap;
  final bool allowEmpty;
  final ValueChanged<T> onChanged;
  final ColorScheme colorScheme;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final fg = selected
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;
    final bg = selected
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;

    return Semantics(
      button: true,
      selected: selected,
      toggled: selected,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.all(radius),
        child: InkWell(
          borderRadius: BorderRadius.all(radius),
          onTap: () {
            if (selected && !allowEmpty) return;
            onChanged(option.value);
          },
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
            decoration: BoxDecoration(
              border: selected
                  ? null
                  : Border.all(color: colorScheme.outlineVariant),
              borderRadius: BorderRadius.all(radius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (option.icon != null) ...[
                  Icon(option.icon, size: 18, color: fg),
                  if (option.label != null) SizedBox(width: gap),
                ],
                if (option.label != null)
                  Text(
                    option.label!,
                    style: textTheme.labelLarge?.copyWith(color: fg),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

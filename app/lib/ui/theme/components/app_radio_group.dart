// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../app_spacing.dart';

class AppRadioOption<T> {
  const AppRadioOption({
    required this.value,
    required this.label,
    this.icon,
    this.color,
  });

  final T value;
  final String label;
  final IconData? icon;

  /// Cor opcional para o ícone (ex.: cor da categoria/fonte via
  /// `context.categoryColors`). Nulo = cor padrão do tema.
  final Color? color;
}

/// Um grupo vertical de RadioListTiles estilo Material 3, substituindo o AppToggleGroup.
/// Mantém consistência visual e acessibilidade baseando-se nos tokens de design do app.
class AppRadioGroup<T> extends StatelessWidget {
  const AppRadioGroup({
    super.key,
    required this.value,
    required this.onChanged,
    required this.options,
  });

  final T value;
  final ValueChanged<T> onChanged;
  final List<AppRadioOption<T>> options;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final opt in options)
          Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.xs),
            child: RadioListTile<T>(
              value: opt.value,
              groupValue: value,
              onChanged: (val) {
                if (val != null) {
                  onChanged(val);
                }
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(spacing.radius),
              ),
              title: Row(
                children: [
                  if (opt.icon != null) ...[
                    Icon(opt.icon, size: 20, color: opt.color),
                    SizedBox(width: spacing.sm),
                  ],
                  Text(opt.label),
                ],
              ),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.symmetric(horizontal: spacing.sm),
            ),
          ),
      ],
    );
  }
}

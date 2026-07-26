import 'package:flutter/material.dart';

enum AppSwitchSize { medium, large }

/// Toggle booleano on/off (estado verdadeiro/falso), distinto de
/// `AppToggleGroup<T>` que seleciona entre opções *nomeadas*. Reservado para
/// boolean de verdade — ver knowledge/concepts/design_system.md (grilling
/// 2026-07-16). Cores de ativo vêm dos tokens do `ColorScheme`.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = AppSwitchSize.medium,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final AppSwitchSize size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: cs.onPrimary,
      activeTrackColor: cs.primary,
      inactiveThumbColor: cs.outline,
      inactiveTrackColor: cs.surfaceContainerHighest,
    );
  }
}

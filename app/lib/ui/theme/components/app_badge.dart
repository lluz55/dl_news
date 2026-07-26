import 'package:flutter/material.dart';

import '../app_status_colors.dart';

/// Âncora da categoria `feedback`: wrapper do `Badge` com cor semântica do
/// `AppStatusColors` (ex.: erro/dev-update em `SettingsScreen`).
/// Ver knowledge/concepts/design_system.md.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    this.label,
    this.isError = false,
    required this.child,
  });

  final String? label;
  final bool isError;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    return Badge(
      label: label != null ? Text(label!) : null,
      backgroundColor: isError ? status.danger : null,
      child: child,
    );
  }
}

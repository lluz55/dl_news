import 'package:flutter/material.dart';

/// Âncora da categoria `data-display`: wrapper do `ListTile` com API
/// declarativa (title/subtitle como String, leading/trailing como Widget).
/// Reutilizável entre os feeds HN e TabNews. Ver
/// knowledge/concepts/design_system.md.
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    this.leading,
    this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final Widget? leading;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: leading,
      title: title != null ? Text(title!) : null,
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing: trailing,
      onTap: onTap,
    );
  }
}

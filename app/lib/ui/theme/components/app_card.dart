import 'package:flutter/material.dart';

import '../app_spacing.dart';

/// Âncora da categoria `surfaces`: wrapper do `Card` com raio/padding dos
/// tokens e suporte opcional a toque ( InkWell). Ver
/// knowledge/concepts/design_system.md.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.child,
    this.onTap,
    this.padding,
    this.margin,
  });

  final Widget? child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final card = Card(
      margin: margin ?? EdgeInsets.zero,
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
    if (onTap == null) return card;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(spacing.radiusLarge),
      child: card,
    );
  }
}

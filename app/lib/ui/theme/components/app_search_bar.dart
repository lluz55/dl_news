import 'package:flutter/material.dart';

import '../app_spacing.dart';

/// Âncora da categoria `navigation`: wrapper do `SearchBar` M3 com padding
/// dos tokens — controle de descoberta/navegação por query.
/// Ver knowledge/concepts/design_system.md.
class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    super.key,
    this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return SearchBar(
      controller: controller,
      hintText: hint,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      padding: WidgetStateProperty.all(
        EdgeInsets.symmetric(horizontal: spacing.md),
      ),
    );
  }
}

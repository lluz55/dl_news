import 'package:flutter/material.dart';

import '../app_spacing.dart';

/// Âncora da categoria `overlay`: helper para `showModalBottomSheet` com o
/// raio superior dos tokens do app. Paralelo a `showSettingsSheet`.
/// Ver knowledge/concepts/design_system.md.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool useSafeArea = true,
}) {
  final spacing = context.spacing;
  final width = MediaQuery.of(context).size.width;

  if (width >= 600) {
    return showDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      builder: (ctx) {
        final dialogSpacing = ctx.spacing;
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(dialogSpacing.radiusLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: EdgeInsets.all(dialogSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  Flexible(child: SingleChildScrollView(child: builder(ctx))),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isDismissible: isDismissible,
    useSafeArea: useSafeArea,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(spacing.radiusLarge),
      ),
    ),
    builder: builder,
  );
}

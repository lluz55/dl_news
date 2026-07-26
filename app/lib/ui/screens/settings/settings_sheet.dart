import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';

Future<T?> showSettingsSheet<T>({
  required BuildContext context,
  required Widget title,
  required Widget child,
}) {
  final spacing = context.spacing;
  final width = MediaQuery.of(context).size.width;

  if (width >= 600) {
    return showDialog<T>(
      context: context,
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: DefaultTextStyle(
                          style: Theme.of(ctx).textTheme.titleMedium!.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                          child: title,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  SizedBox(height: dialogSpacing.md),
                  Flexible(child: SingleChildScrollView(child: child)),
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
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(spacing.md, 0, spacing.md, spacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DefaultTextStyle(
            style: Theme.of(ctx).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.w600,
                ),
            child: title,
          ),
          SizedBox(height: spacing.md),
          Flexible(child: SingleChildScrollView(child: child)),
        ],
      ),
    ),
  );
}

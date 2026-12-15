import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';

/// "Por que isso aconteceu?": explicação simples com os detalhes técnicos
/// recolhidos.
Future<void> showExplainDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String technical,
  List<Widget> actions = const [],
}) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              TechnicalDetails(technical),
            ],
          ),
        ),
      ),
      actions: [
        ...actions,
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.actionClose),
        ),
      ],
    ),
  );
}

class TechnicalDetails extends StatelessWidget {
  const TechnicalDetails(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(
        AppLocalizations.of(context)!.technicalDetails,
        style: theme.textTheme.labelLarge,
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [SelectableText(text, style: theme.textTheme.bodySmall)],
    );
  }
}

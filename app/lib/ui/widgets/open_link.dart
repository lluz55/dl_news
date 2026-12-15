import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/gen/app_localizations.dart';
import 'explain_dialog.dart';

/// Abre [url] no navegador interno (Custom Tabs/Safari View). Quando não dá,
/// abre no navegador do sistema e oferece a explicação do porquê.
Future<void> openLink(BuildContext context, String url) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final dialogContext = Navigator.of(context, rootNavigator: true).context;
  final uri = Uri.tryParse(url);
  if (uri == null) return;

  final String reason;
  String? error;
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    reason = l10n.browserReasonScheme;
  } else if (kIsWeb) {
    reason = l10n.browserReasonWeb;
  } else if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    reason = l10n.browserReasonDesktop;
  } else {
    try {
      if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) return;
    } catch (e) {
      error = '$e';
    }
    reason = l10n.browserReasonFailed;
  }

  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    error = [error, '$e'].nonNulls.join('\n');
  }

  void explain() {
    if (!dialogContext.mounted) return;
    showExplainDialog(
      dialogContext,
      title: opened ? l10n.browserExternalTitle : l10n.browserFailedTitle,
      message: reason,
      technical: [
        'URL: $url',
        'platform: ${kIsWeb ? 'web' : defaultTargetPlatform.name}',
        'LaunchMode.inAppBrowserView',
        if (error != null) error,
      ].join('\n'),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: url)),
          child: Text(l10n.browserCopyLink),
        ),
      ],
    );
  }

  if (!opened) return explain();
  messenger?.showSnackBar(SnackBar(
    content: Text(l10n.browserOpenedExternally),
    action: SnackBarAction(label: l10n.explainWhy, onPressed: explain),
  ));
}

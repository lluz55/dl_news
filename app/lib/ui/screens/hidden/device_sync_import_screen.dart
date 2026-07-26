import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import '../../../crypto/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import 'qr_scanner_screen.dart';

/// Vincula este dispositivo à identidade de outro: escaneia a nsec
/// mostrada por `DeviceSyncExportScreen` e substitui a chave local (SPEC
/// §7.2 — sync entre dispositivos do dono depende de terem a mesma
/// chave). Ação destrutiva para a identidade atual deste dispositivo —
/// por isso a confirmação explícita antes de gravar, mesmo espírito do
/// diálogo de reset em `SettingsScreen`.
class DeviceSyncImportScreen extends ConsumerWidget {
  const DeviceSyncImportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.hiddenDeviceSyncImportTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: EdgeInsets.all(spacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.hiddenDeviceSyncImportExplanation,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                SizedBox(height: spacing.lg),
                FilledButton.icon(
                  onPressed: () => _scanAndConfirm(context, ref, l10n),
                  icon: const Icon(Icons.qr_code_scanner_outlined),
                  label: Text(l10n.hiddenDeviceSyncImportScanAction),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _scanAndConfirm(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (context) => QrScannerScreen(
          title: l10n.hiddenDeviceSyncImportScanTitle,
          instruction: l10n.qrScannerInstruction,
        ),
      ),
    );
    if (scanned == null || !context.mounted) return;

    final nostr.Keys keys;
    try {
      keys = nostr.Keys(scanned);
    } on Object {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.hiddenDeviceSyncImportInvalidCode)),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.hiddenDeviceSyncImportConfirmTitle),
        content: Text(l10n.hiddenDeviceSyncImportConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.hiddenDeviceSyncImportConfirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await ref.read(keyManagerProvider).save(keys.secret);
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.hiddenDeviceSyncImportDoneTitle),
        content: Text(l10n.hiddenDeviceSyncImportDone),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionOk),
          ),
        ],
      ),
    );
    if (context.mounted) Navigator.of(context).pop();
  }
}

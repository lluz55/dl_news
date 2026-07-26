import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../domain/chat/chat_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

/// Mostra a nsec (chave secreta) deste dispositivo como QR, para vincular
/// um segundo dispositivo à mesma identidade — sync entre dispositivos do
/// próprio dono depende de terem a mesma chave (SPEC §7.2,
/// knowledge/concepts/sync.md). É o segredo mais sensível do app (a
/// mesma chave que cifra tudo, knowledge/concepts/security.md), por isso
/// exige um toque explícito antes de revelar: mitiga exposição acidental
/// e "shoulder surfing" (alguém vendo por cima do ombro).
class DeviceSyncExportScreen extends ConsumerStatefulWidget {
  const DeviceSyncExportScreen({super.key});

  @override
  ConsumerState<DeviceSyncExportScreen> createState() =>
      _DeviceSyncExportScreenState();
}

class _DeviceSyncExportScreenState
    extends ConsumerState<DeviceSyncExportScreen> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final scheme = Theme.of(context).colorScheme;
    final nsec = ref.watch(ownNostrKeysProvider).nsec;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.hiddenDeviceSyncExportTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: EdgeInsets.all(spacing.md),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(spacing.radius),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_outlined,
                        color: scheme.onErrorContainer,
                      ),
                      SizedBox(width: spacing.sm),
                      Expanded(
                        child: Text(
                          l10n.hiddenDeviceSyncExportWarning,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: spacing.lg),
                if (!_revealed)
                  FilledButton.icon(
                    onPressed: () => setState(() => _revealed = true),
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(l10n.hiddenDeviceSyncExportReveal),
                  )
                else ...[
                  Center(
                    child: Container(
                      padding: EdgeInsets.all(spacing.md),
                      // Fundo/módulos fixos em branco: contraste de QR
                      // code é requisito técnico de leitura pela câmera,
                      // não escolha visual (mesma razão do preto puro
                      // fixo em `AppTheme.trueDark`).
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(spacing.radius),
                      ),
                      child: QrImageView(
                        data: nsec,
                        version: QrVersions.auto,
                        size: 240,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  Container(
                    padding: EdgeInsets.all(spacing.md),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(spacing.radius),
                    ),
                    child: SelectableText(
                      nsec,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(
                            fontFamily: 'monospace',
                          ),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() => _revealed = false),
                          icon: const Icon(Icons.visibility_off_outlined),
                          label: Text(l10n.hiddenDeviceSyncExportHideAgain),
                        ),
                      ),
                      SizedBox(width: spacing.sm),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () =>
                              _copyToClipboard(context, l10n, nsec),
                          icon: const Icon(Icons.copy_outlined),
                          label: Text(l10n.hiddenDeviceSyncExportCopy),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copyToClipboard(
    BuildContext context,
    AppLocalizations l10n,
    String nsec,
  ) async {
    await Clipboard.setData(ClipboardData(text: nsec));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.hiddenMyConnectionCopied)));
  }
}

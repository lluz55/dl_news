import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../domain/chat/chat_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

/// Mostra a própria npub para o usuário compartilhar fora do app (SPEC do
/// disfarce, Fase E) — a outra ponta do fluxo de
/// `ConversationsScreen._showAddContactDialog`:
/// sem isto não havia como um dos lados descobrir a própria chave para
/// passar ao outro.
class MyConnectionScreen extends ConsumerWidget {
  const MyConnectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final npub = ref.watch(ownNostrKeysProvider).npub;
    final spacing = context.spacing;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.hiddenMyConnectionTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(spacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.hiddenMyConnectionExplanation,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                SizedBox(height: spacing.lg),
                Center(
                  child: Container(
                    padding: EdgeInsets.all(spacing.md),
                    // Fundo/módulos fixos em branco/preto, independente do
                    // tema: contraste de QR code é um requisito técnico de
                    // leitura pela câmera, não uma escolha visual (mesma
                    // razão do preto puro fixo em `AppTheme.trueDark`).
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(spacing.radius),
                    ),
                    child: QrImageView(
                      data: npub,
                      version: QrVersions.auto,
                      size: 220,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                SizedBox(height: spacing.lg),
                Container(
                  padding: EdgeInsets.all(spacing.md),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(spacing.radius),
                  ),
                  child: SelectableText(
                    npub,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
                SizedBox(height: spacing.md),
                FilledButton.icon(
                  onPressed: () => _copyToClipboard(context, l10n, npub),
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(l10n.hiddenMyConnectionCopy),
                ),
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
    String npub,
  ) async {
    await Clipboard.setData(ClipboardData(text: npub));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.hiddenMyConnectionCopied)));
  }
}

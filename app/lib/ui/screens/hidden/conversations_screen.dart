import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import '../../../domain/chat/chat_contact.dart';
import '../../../domain/chat/chat_providers.dart';
import '../../../domain/chat/chat_thread.dart';
import '../../../domain/chat/hidden_vault_state.dart';
import '../../../domain/chat/pubkey_codec.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'chat_thread_screen.dart';
import 'my_connection_screen.dart';
import 'qr_scanner_screen.dart';
import 'vault_security_settings_screen.dart';

/// Lista única de conversas do chat oculto (SPEC do disfarce, Fase E) — só
/// alcançável depois do gatilho secreto revelar a [HiddenShell] (Fase F).
/// Nunca aparece em nenhuma rota do `go_router` do disfarce.
///
/// Uma única lista (tipo WhatsApp/Telegram) para toda thread com pelo menos
/// uma mensagem ou aberta uma vez — contato salvo ou não (`chatThreadsProvider`
/// já inclui as duas situações, só a prévia/alias muda). Substitui a antiga
/// dupla `ContactsScreen`/`PendingConversationsScreen`: manter duas telas
/// separadas obrigava conferir as duas pra saber se uma mensagem chegou.
class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Garante que o recebimento de mensagens está ativo enquanto esta tela
    // (ou qualquer coisa dentro da shell oculta) estiver montada.
    ref.watch(chatIncomingWatcherProvider);

    final threadsAsync = ref.watch(chatThreadsProvider);
    final ownPubkey = ref.watch(ownNostrKeysProvider).public;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.hiddenConversationsTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_outlined),
            tooltip: l10n.hiddenMyConnectionTooltip,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const MyConnectionScreen(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.shield_outlined),
            tooltip: l10n.hiddenSecurityTooltip,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const VaultSecuritySettingsScreen(),
              ),
            ),
          ),
          // Único lugar no app inteiro com um botão de "sair do baú" — de
          // propósito: nada no disfarce aponta para cá (SPEC do disfarce).
          IconButton(
            icon: const Icon(Icons.lock_outline),
            onPressed: () => ref.read(hiddenVaultStateProvider.notifier).lock(),
          ),
        ],
      ),
      body: threadsAsync.when(
        data: (threads) {
          if (threads.isEmpty) {
            return Center(child: Text(l10n.hiddenConversationsEmpty));
          }
          final contacts = ref.watch(chatContactsProvider).valueOrNull;
          return ListView.builder(
            itemCount: threads.length,
            itemBuilder: (context, index) {
              final thread = threads[index];
              final peerPubkey = thread.participantPubkeys
                  .firstWhere((pubkey) => pubkey != ownPubkey);
              final contact = _matchingContact(contacts, peerPubkey);
              return _ConversationTile(
                thread: thread,
                peerPubkey: peerPubkey,
                contact: contact,
              );
            },
          );
        },
        error: (error, stack) => Center(child: Text('$error')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddContactDialog(context, ref, l10n),
        tooltip: l10n.hiddenAddContactTooltip,
        child: const Icon(Icons.person_add_outlined),
      ),
    );
  }

  ChatContact? _matchingContact(List<ChatContact>? contacts, String pubkey) {
    if (contacts == null) return null;
    for (final contact in contacts) {
      if (contact.pubkey == pubkey) return contact;
    }
    return null;
  }

  Future<void> _showAddContactDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final aliasController = TextEditingController();
    final pubkeyController = TextEditingController();
    String? error;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(l10n.hiddenAddContactDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: aliasController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.hiddenAddContactAliasHint,
                ),
              ),
              TextField(
                controller: pubkeyController,
                decoration: InputDecoration(
                  hintText: l10n.hiddenAddContactPubkeyHint,
                  errorText: error,
                  suffixIcon: qrScanSupported
                      ? IconButton(
                          icon: const Icon(Icons.qr_code_scanner_outlined),
                          tooltip: l10n.hiddenAddContactScanTooltip,
                          onPressed: () async {
                            final scanned = await Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push<String>(
                              MaterialPageRoute(
                                builder: (context) => QrScannerScreen(
                                  title: l10n.hiddenAddContactScanTitle,
                                  instruction: l10n.qrScannerInstruction,
                                ),
                              ),
                            );
                            if (scanned == null) return;
                            final decoded = decodePublicKeyInput(scanned);
                            setState(() {
                              pubkeyController.text = decoded ?? scanned;
                              error = decoded == null
                                  ? l10n.hiddenAddContactInvalidPubkey
                                  : null;
                            });
                          },
                        )
                      : null,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () {
                if (decodePublicKeyInput(pubkeyController.text) == null) {
                  setState(() => error = l10n.hiddenAddContactInvalidPubkey);
                  return;
                }
                Navigator.of(context).pop(true);
              },
              child: Text(l10n.actionSave),
            ),
          ],
        ),
      ),
    );

    if (result != true) return;
    final pubkey = decodePublicKeyInput(pubkeyController.text);
    final alias = aliasController.text.trim();
    if (pubkey == null || alias.isEmpty) return;

    await ref
        .read(chatRepositoryProvider)
        .addContact(pubkey: pubkey, alias: alias);
    if (!context.mounted) return;
    // Abre a conversa na hora: sem isto, um contato recém-criado sem
    // nenhuma mensagem ainda não tem thread (`ensureThreadWith` só roda ao
    // abrir `ChatThreadScreen`), então nunca apareceria nesta lista — o
    // mesmo "novo chat abre vazio" de qualquer mensageiro.
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ChatThreadScreen(
            peerPubkey: pubkey,
            peerAlias: alias,
          ),
        ),
      ),
    );
  }
}

class _ConversationTile extends ConsumerWidget {
  const _ConversationTile({
    required this.thread,
    required this.peerPubkey,
    required this.contact,
  });

  final ChatThread thread;
  final String peerPubkey;
  final ChatContact? contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final messages = ref.watch(chatMessagesProvider(thread.id)).valueOrNull;
    final preview = messages?.isNotEmpty == true ? messages!.last.body : null;

    final title = contact?.alias ?? _shortNpub(peerPubkey);

    return ListTile(
      key: ValueKey(thread.id),
      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
      title: Text(title),
      subtitle: Text(
        preview ?? l10n.hiddenChatEmpty,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ChatThreadScreen(
            peerPubkey: peerPubkey,
            peerAlias: title,
          ),
        ),
      ),
    );
  }

  String _shortNpub(String pubkey) {
    final npub = nostr.Bech32Entity.encode(
      prefix: nostr.Nip19Prefix.npub,
      data: pubkey,
    );
    return '${npub.substring(0, 16)}…';
  }
}

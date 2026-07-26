import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/chat/chat_contact.dart';
import '../../../domain/chat/chat_message.dart';
import '../../../domain/chat/chat_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../ui/theme/components/app_text_field.dart';

class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({
    super.key,
    required this.peerPubkey,
    required this.peerAlias,
  });

  final String peerPubkey;
  final String peerAlias;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  final _messageController = TextEditingController();
  String? _threadId;

  @override
  void initState() {
    super.initState();
    ref
        .read(chatRepositoryProvider)
        .ensureThreadWith(widget.peerPubkey)
        .then((threadId) {
      if (!mounted) return;
      setState(() => _threadId = threadId);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _messageController.text.trim();
    if (body.isEmpty) return;
    _messageController.clear();

    final engine = await ref.read(chatSyncEngineProvider.future);
    final keys = ref.read(ownNostrKeysProvider);
    await engine.sendMessage(
      peerPubkey: widget.peerPubkey,
      body: body,
      ownSecretKey: keys.secret,
      ownPublicKey: keys.public,
    );
  }

  ChatContact? _matchingContact(List<ChatContact>? contacts) {
    if (contacts == null) return null;
    for (final contact in contacts) {
      if (contact.pubkey == widget.peerPubkey) return contact;
    }
    return null;
  }

  Future<void> _showSaveContactDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final aliasController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.hiddenChatSaveContactTooltip),
        content: TextField(
          controller: aliasController,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l10n.hiddenAddContactAliasHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    );

    if (result != true) return;
    final alias = aliasController.text.trim();
    if (alias.isEmpty) return;
    await ref
        .read(chatRepositoryProvider)
        .addContact(pubkey: widget.peerPubkey, alias: alias);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final threadId = _threadId;
    final ownPubkey = ref.watch(ownNostrKeysProvider).public;
    final messagesAsync = threadId == null
        ? const AsyncValue<List<ChatMessage>>.loading()
        : ref.watch(chatMessagesProvider(threadId));
    final matchingContact =
        _matchingContact(ref.watch(chatContactsProvider).valueOrNull);

    return Scaffold(
      appBar: AppBar(
        title: Text(matchingContact?.alias ?? widget.peerAlias),
        actions: [
          if (matchingContact == null)
            IconButton(
              icon: const Icon(Icons.person_add_outlined),
              tooltip: l10n.hiddenChatSaveContactTooltip,
              onPressed: () => _showSaveContactDialog(context, l10n),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messagesAsync.when(
              data: (messages) {
                if (messages.isEmpty) {
                  return Center(child: Text(l10n.hiddenChatEmpty));
                }
                return ListView.builder(
                  reverse: true,
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[messages.length - 1 - index];
                    final isOwn = message.senderPubkey == ownPubkey;
                    return Align(
                      alignment:
                          isOwn ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isOwn
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(message.body),
                      ),
                    );
                  },
                );
              },
              error: (error, stack) => Center(child: Text('$error')),
              loading: () => const Center(child: CircularProgressIndicator()),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _messageController,
                      hint: l10n.hiddenChatMessageHint,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send),
                    tooltip: l10n.hiddenChatSendTooltip,
                    onPressed: _send,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:developer' as developer;

import 'package:nostr/nostr.dart' as nostr;
import 'package:uuid/uuid.dart';

import '../domain/chat/chat_message.dart';
import '../domain/chat/chat_repository.dart';
import 'nostr/kinds.dart';
import 'nostr/nip17_message_codec.dart';
import 'nostr/relay_pool.dart';

/// Motor de sincronização do chat oculto (SPEC do disfarce, Fase E): usa o
/// mesmo [RelayPool] compartilhado do disfarce (SPEC — tráfego de rede não
/// denuncia um canal separado), diferenciando só pelo `kind`
/// ([nip17GiftWrapKind]) do evento Nostr.
///
/// Não gerencia a conexão do [RelayPool] — mesmo motivo do [SyncEngine]
/// do disfarce: quem constrói o pool decide o ciclo de vida da conexão.
class ChatSyncEngine {
  ChatSyncEngine({
    required RelayPool relayPool,
    required ChatRepository repository,
  })  : _relayPool = relayPool,
        _repository = repository;

  final RelayPool _relayPool;
  final ChatRepository _repository;
  static const _uuid = Uuid();

  /// Envia uma mensagem para [peerPubkey]: salva localmente (otimista,
  /// aparece na UI antes de qualquer confirmação de relay) e publica o
  /// gift wrap (SPEC §10.2: nunca em texto plano).
  Future<void> sendMessage({
    required String peerPubkey,
    required String body,
    required String ownSecretKey,
    required String ownPublicKey,
  }) async {
    final threadId = await _repository.ensureThreadWith(peerPubkey);
    final message = ChatMessage(
      id: _uuid.v4(),
      threadId: threadId,
      senderPubkey: ownPublicKey,
      body: body,
      sentAt: DateTime.now(),
    );
    await _repository.saveMessage(message);

    final event = await Nip17MessageCodec.wrap(
      message: message,
      senderSecretKey: ownSecretKey,
      recipientPubkey: peerPubkey,
    );
    _relayPool.publish(event.toMap());
  }

  /// Mantém uma subscrição ativa para mensagens endereçadas ao próprio
  /// pubkey — cada gift wrap decifrado é resolvido para a thread certa
  /// (`ensureThreadWith`, nunca confia no `threadId` que a outra ponta
  /// mandaria) e salvo. Emite depois de cada mensagem aplicada (útil para
  /// a UI/testes saberem que uma rodada terminou).
  Stream<void> watchIncoming({
    required String ownSecretKey,
    required String ownPublicKey,
  }) {
    const subscriptionId = 'chat-inbox';
    _relayPool.subscribe(subscriptionId, [
      {
        'kinds': [nip17GiftWrapKind],
        '#p': [ownPublicKey],
      },
    ]);

    return _relayPool.events
        .where((event) => event['kind'] == nip17GiftWrapKind)
        .asyncMap((raw) => _handleIncoming(raw, ownSecretKey: ownSecretKey));
  }

  Future<void> _handleIncoming(
    Map<String, Object?> raw, {
    required String ownSecretKey,
  }) async {
    final nostr.Event giftWrap;
    try {
      giftWrap = nostr.Event.fromMap(
        Map<String, dynamic>.from(raw),
        verify: false, // GiftWrap.unwrap já valida a assinatura do wrap.
      );
    } on Object {
      return;
    }

    final message = await Nip17MessageCodec.unwrap(
      giftWrap: giftWrap,
      recipientSecretKey: ownSecretKey,
    );
    if (message == null) return;

    // Resiliência: uma falha ao resolver a thread/salvar (ex.: erro do
    // banco) não pode escapar como erro não tratado — a stream `watchIncoming`
    // é consumida por um `.listen` sem onError. Descarta e registra.
    try {
      final threadId = await _repository.ensureThreadWith(message.senderPubkey);
      await _repository.saveMessage(message.copyWith(threadId: threadId));
    } on Object catch (e, st) {
      developer.log('mensagem recebida descartada',
          name: 'chat', error: e, stackTrace: st);
    }
  }
}

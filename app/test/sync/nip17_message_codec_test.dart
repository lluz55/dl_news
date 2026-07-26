import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/domain/chat/chat_message.dart';
import 'package:dl_news/sync/nostr/kinds.dart';
import 'package:dl_news/sync/nostr/nip17_message_codec.dart';

void main() {
  test(
    'wrap produz um evento kind=1059 assinado por uma chave efêmera',
    () async {
      final alice = nostr.Keys.generate();
      final bob = nostr.Keys.generate();
      final message = ChatMessage(
        id: 'msg-1',
        threadId: 'thread-1',
        senderPubkey: alice.public,
        // String longa e pouco comum de propósito: o ciphertext é base64,
        // então uma substring curta (ex. "oi") pode coincidentemente
        // aparecer nele por puro acaso — um marcador assim, bem mais longo
        // que qualquer run de base64 repetir por coincidência, evita um
        // teste instável.
        body: 'marcador-de-teste-nao-deve-vazar-em-claro-8f3a91',
        sentAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      final event = await Nip17MessageCodec.wrap(
        message: message,
        senderSecretKey: alice.secret,
        recipientPubkey: bob.public,
      );

      expect(event.kind, nip17GiftWrapKind);
      // Assinado por uma chave efêmera — nunca a de Alice, no evento público.
      expect(event.pubkey, isNot(alice.public));
      expect(event.isValid(), isTrue);
      // Conteúdo nunca aparece em claro no evento publicado.
      expect(
        event.content,
        isNot(contains('marcador-de-teste-nao-deve-vazar-em-claro-8f3a91')),
      );
    },
  );

  test(
    'unwrap recupera a mensagem original e o pubkey real do remetente',
    () async {
      final alice = nostr.Keys.generate();
      final bob = nostr.Keys.generate();
      final message = ChatMessage(
        id: 'msg-1',
        threadId: 'thread-1',
        senderPubkey: alice.public,
        body: 'oi, tudo bem?',
        sentAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      final event = await Nip17MessageCodec.wrap(
        message: message,
        senderSecretKey: alice.secret,
        recipientPubkey: bob.public,
      );

      final unwrapped = await Nip17MessageCodec.unwrap(
        giftWrap: event,
        recipientSecretKey: bob.secret,
      );

      expect(unwrapped, isNotNull);
      expect(unwrapped!.id, 'msg-1');
      expect(unwrapped.body, 'oi, tudo bem?');
      expect(unwrapped.senderPubkey, alice.public);
      expect(unwrapped.sentAt, message.sentAt);
      // threadId nunca viaja no payload — quem chama resolve por fora.
      expect(unwrapped.threadId, isEmpty);
    },
  );

  test('unwrap com a chave errada retorna null (não lança)', () async {
    final alice = nostr.Keys.generate();
    final bob = nostr.Keys.generate();
    final mallory = nostr.Keys.generate();
    final message = ChatMessage(
      id: 'msg-1',
      threadId: 'thread-1',
      senderPubkey: alice.public,
      body: 'segredo',
      sentAt: DateTime.now(),
    );

    final event = await Nip17MessageCodec.wrap(
      message: message,
      senderSecretKey: alice.secret,
      recipientPubkey: bob.public,
    );

    final result = await Nip17MessageCodec.unwrap(
      giftWrap: event,
      recipientSecretKey: mallory.secret,
    );

    expect(result, isNull);
  });
}

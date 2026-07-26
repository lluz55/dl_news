import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:nostr/nostr.dart' as nostr;

import '../../domain/chat/chat_message.dart';

/// Empacota/desempacota mensagens do chat oculto como DMs privadas NIP-17
/// (seladas + gift-wrapped sobre NIP-44, NIP-59) — usa `package:nostr`
/// (`Nip17`/`GiftWrap`), que já implementa rumor→seal→gift wrap por baixo;
/// esta camada só serializa o corpo em JSON e resolve chaves.
///
/// `threadId` nunca viaja no payload: é determinístico a partir do par de
/// pubkeys (`ChatThread.idFor`) — cada ponta recalcula o mesmo id
/// localmente ao receber, em vez de confiar num campo auto-declarado pelo
/// remetente.
class Nip17MessageCodec {
  static Future<nostr.Event> wrap({
    required ChatMessage message,
    required String senderSecretKey,
    required String recipientPubkey,
  }) {
    final payload = jsonEncode({
      'id': message.id,
      'body': message.body,
      'sentAt': message.sentAt.millisecondsSinceEpoch,
    });
    return nostr.Nip17.create(
      message: payload,
      authorSecretKey: senderSecretKey,
      recipientPubkey: recipientPubkey,
    );
  }

  /// `threadId` do resultado é sempre vazio — quem chama resolve o id real
  /// via `ChatRepository.ensureThreadWith(senderPubkey)` antes de salvar.
  /// Retorna `null` se o evento não puder ser decifrado/validado (não
  /// endereçado a nós, adulterado, etc.) em vez de lançar — um gift wrap
  /// malformado vindo de um relay não confiável nunca deve derrubar quem
  /// está consumindo o stream de mensagens.
  static Future<ChatMessage?> unwrap({
    required nostr.Event giftWrap,
    required String recipientSecretKey,
  }) async {
    // O unwrap NIP-17 é uma dupla decifra NIP-44 (gift wrap → seal → rumor),
    // CPU-bound e no caminho de recebimento (um burst da caixa de entrada
    // não pode causar jank) — roda no isolate de fundo via `compute`. O
    // `Event` não é enviado direto ao isolate (é reconstruído lá a partir do
    // `toMap()`, que é dado puro e serializável).
    try {
      return await compute(
        _unwrap,
        _UnwrapParams(giftWrap.toMap(), recipientSecretKey),
      );
    } on Object {
      return null;
    }
  }
}

class _UnwrapParams {
  const _UnwrapParams(this.giftWrapMap, this.recipientSecretKey);
  final Map<String, dynamic> giftWrapMap;
  final String recipientSecretKey;
}

/// Nível superior (exigência do `compute`) — roda no isolate de fundo.
/// Uma exceção aqui (evento não endereçado a nós, adulterado) propaga como
/// erro do `Future`; quem chama ([Nip17MessageCodec.unwrap]) a converte em
/// `null`.
Future<ChatMessage?> _unwrap(_UnwrapParams p) async {
  final giftWrap = nostr.Event.fromMap(p.giftWrapMap, verify: false);
  final rumor = await nostr.Nip17.parse(
    giftWrap: giftWrap,
    recipientSecretKey: p.recipientSecretKey,
  );
  final decoded = jsonDecode(rumor.content) as Map<String, dynamic>;
  return ChatMessage(
    id: decoded['id'] as String,
    threadId: '',
    senderPubkey: rumor.pubkey,
    body: decoded['body'] as String,
    sentAt: DateTime.fromMillisecondsSinceEpoch(decoded['sentAt'] as int),
  );
}

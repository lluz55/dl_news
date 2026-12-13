import 'package:flutter/foundation.dart' show compute;
import 'package:nostr/nostr.dart' as nostr;

/// Identidade Nostr que assina e cifra (SPEC §10.1) sem expor a chave
/// secreta a quem a usa. Android/Linux: [LocalKeySigner] (chave no storage
/// seguro, ver `KeyManager`). Web: NIP-07 (`Nip07Signer`) — a chave fica na
/// extensão do navegador e nunca entra no app.
///
/// NIP-44 aqui opera sobre `String` (como na spec e no `window.nostr`);
/// quem cifra bytes (ex.: protobuf do sync) passa por base64 antes —
/// mesmo envelope de `shared/PROTOCOL.md` §2.
abstract class NostrSigner {
  /// Pubkey hex (x-only, 64 chars) desta identidade.
  String get publicKey;

  /// Assina um evento e devolve o mapa completo (com `id`, `pubkey`, `sig`).
  Future<Map<String, Object?>> signEvent({
    required int kind,
    required String content,
    List<List<String>> tags = const [],
    int? createdAt,
  });

  Future<String> nip44Encrypt(String peerPublicKey, String plaintext);

  Future<String> nip44Decrypt(String peerPublicKey, String payload);
}

/// [NostrSigner] sobre uma chave secreta local. A decifra roda num isolate
/// (`compute`) porque o recebimento vem em rajada (SPEC §11); a cifra é
/// pontual (um envio por mutação) e fica inline.
class LocalKeySigner implements NostrSigner {
  LocalKeySigner(this._keys);

  final nostr.Keys _keys;

  @override
  String get publicKey => _keys.public;

  @override
  Future<Map<String, Object?>> signEvent({
    required int kind,
    required String content,
    List<List<String>> tags = const [],
    int? createdAt,
  }) async =>
      nostr.Event.from(
        kind: kind,
        content: content,
        secretKey: _keys.secret,
        tags: tags,
        createdAt: createdAt,
      ).toMap();

  @override
  Future<String> nip44Encrypt(String peerPublicKey, String plaintext) =>
      nostr.Nip44.encrypt(
        plaintext: plaintext,
        senderSecretKey: _keys.secret,
        recipientPubkey: peerPublicKey,
      );

  @override
  Future<String> nip44Decrypt(String peerPublicKey, String payload) =>
      compute(_decrypt, (_keys.secret, peerPublicKey, payload));
}

Future<String> _decrypt((String, String, String) p) => nostr.Nip44.decrypt(
      payload: p.$3,
      recipientSecretKey: p.$1,
      senderPubkey: p.$2,
    );

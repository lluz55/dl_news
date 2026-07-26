import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:nostr/nostr.dart' as nostr;

/// Cifra dos payloads sincronizados (SPEC §7.2, §10.2): NIP-44 v2
/// (ChaCha20 + HMAC), auto-cifra (remetente e destinatário são a mesma
/// identidade — os próprios dispositivos do usuário).
///
/// Interface isolada de qualquer pacote específico para que a implementação
/// possa ser trocada sem tocar em [SyncEngine] nem nos testes que dependem
/// desta interface.
abstract class Nip44Cipher {
  /// Cifra `plaintext` (bytes do protobuf serializado) usando a chave
  /// secreta e a própria chave pública como par (auto-cifra).
  Future<String> encrypt({
    required String secretKeyHex,
    required String ownPublicKeyHex,
    required List<int> plaintext,
  });

  Future<List<int>> decrypt({
    required String secretKeyHex,
    required String ownPublicKeyHex,
    required String ciphertext,
  });
}

/// Implementação real sobre `package:nostr` (`Encryption`/`Nip44`), coberta
/// pelos vetores de teste oficiais da NIP-44 em
/// `test/sync/nip44_cipher_test.dart`.
///
/// `Encryption.encrypt`/`decrypt` operam sobre `String` (fazem UTF-8
/// internamente) — `plaintext` aqui é sempre bytes de protobuf, que não são
/// necessariamente UTF-8 válido. Por isso o adaptador passa os bytes por
/// base64 antes de entregar ao NIP-44: o base64 é ASCII puro, então o
/// UTF-8 interno do pacote é um no-op, e o payload final continua sendo
/// exatamente o que o NIP-44 produz (nenhuma camada extra de cifra).
class RealNip44Cipher implements Nip44Cipher {
  const RealNip44Cipher();

  @override
  Future<String> encrypt({
    required String secretKeyHex,
    required String ownPublicKeyHex,
    required List<int> plaintext,
  }) {
    // Inline de propósito (ao contrário de [decrypt]): cifra só acontece no
    // ENVIO, que é uma operação única disparada por ação do usuário (um push
    // por mutação), nunca em rajada — o spawn de um isolate por `compute` a
    // cada envio custaria mais (cold start) do que a própria cifra de um
    // delta pequeno. O ganho de tirar cripto da UI thread é no RECEBIMENTO
    // (rajada de eventos), coberto por [decrypt].
    return nostr.Nip44.encrypt(
      plaintext: base64Encode(plaintext),
      senderSecretKey: secretKeyHex,
      recipientPubkey: ownPublicKeyHex,
    );
  }

  @override
  Future<List<int>> decrypt({
    required String secretKeyHex,
    required String ownPublicKeyHex,
    required String ciphertext,
  }) {
    return compute(
      _decrypt,
      _DecryptParams(secretKeyHex, ownPublicKeyHex, ciphertext),
    );
  }
}

class _DecryptParams {
  const _DecryptParams(
      this.secretKeyHex, this.ownPublicKeyHex, this.ciphertext);
  final String secretKeyHex;
  final String ownPublicKeyHex;
  final String ciphertext;
}

/// Nível superior (exigência do `compute`) — decifra no isolate de fundo.
Future<List<int>> _decrypt(_DecryptParams p) async {
  final decoded = await nostr.Nip44.decrypt(
    payload: p.ciphertext,
    recipientSecretKey: p.secretKeyHex,
    senderPubkey: p.ownPublicKeyHex,
  );
  return base64Decode(decoded);
}

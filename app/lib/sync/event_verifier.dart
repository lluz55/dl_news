import 'package:flutter/foundation.dart' show compute;
import 'package:nostr/nostr.dart' as nostr;

/// Verificação de assinatura dos eventos Nostr recebidos (SPEC §10.2, §10.3):
/// relays não são confiáveis — nenhum evento é aplicado no store local sem
/// que a assinatura Schnorr (secp256k1) seja verificada primeiro.
///
/// Interface isolada de qualquer pacote específico pelo mesmo motivo de
/// [Nip44Cipher] (ver `nip44_cipher.dart`): a implementação real pode ser
/// trocada sem tocar em [SyncEngine] nem nos testes que dependem desta
/// interface.
abstract class EventVerifier {
  /// Retorna `true` se `event` tem uma assinatura Schnorr válida para o seu
  /// `pubkey`/`id` declarados. Eventos que falham aqui devem ser descartados
  /// antes de qualquer decifra ou merge no store local.
  ///
  /// Assíncrono porque a verificação Schnorr/secp256k1 é CPU-bound e roda
  /// fora da UI thread (ver [RealEventVerifier]) — um burst de eventos no
  /// bootstrap não pode causar jank (knowledge/concepts/performance.md).
  Future<bool> verify(Map<String, Object?> event);
}

/// Função de nível superior (exigência do `compute`): recomputa o `id`
/// canônico e verifica a assinatura Schnorr/BIP-340. Roda no isolate de
/// fundo, longe da UI thread.
bool verifyEventSignature(Map<String, Object?> event) {
  try {
    final normalized = Map<String, dynamic>.from(event);
    return nostr.Event.fromMap(normalized, verify: false).isValid();
  } on Object {
    return false;
  }
}

/// Implementação real sobre `package:nostr` (`Event.fromMap` +
/// `Event.isValid()`, que recomputa o `id` canônico e verifica a assinatura
/// Schnorr/BIP-340) — coberta por vetores de assinatura válida/inválida/
/// adulterada em `test/sync/event_verifier_test.dart`.
///
/// Nunca deixa uma exceção escapar: um evento malformado vindo de um relay
/// não confiável (campo ausente, tipo errado, JSON incoerente) é tratado
/// como "assinatura inválida", não como erro de programa — o pool de relays
/// não pode ser derrubado por um evento ofensor (SPEC §10.3).
class RealEventVerifier implements EventVerifier {
  const RealEventVerifier();

  @override
  Future<bool> verify(Map<String, Object?> event) =>
      compute(verifyEventSignature, event);
}

import 'dart:async';

import 'sequence_buffer.dart';
import 'vault_key_derivation.dart';

/// As duas chaves candidatas resultantes de uma sequência completa — nunca
/// se sabe qual delas (se alguma) é "a certa" neste ponto; só tentar abrir
/// algo cifrado com elas (Fase D, `hidden_database.dart`)
/// decide isso. Por isso esta classe não sabe nada sobre bancos/telas — só
/// orquestra buffer → derivação.
class VaultUnlockAttempt {
  const VaultUnlockAttempt({
    required this.revealKey,
    required this.panicKey,
  });

  final List<int> revealKey;
  final List<int> panicKey;
}

/// Liga um [SequenceBuffer] à derivação de chave: toda vez que uma
/// sequência completa, deriva as duas chaves candidatas (em isolate,
/// Argon2id é caro de propósito) e notifica [onAttempt].
///
/// Nunca compara a sequência capturada com nada — sem essa comparação, não
/// há "if (sequência == segredo)" em lugar nenhum do código para uma
/// engenharia reversa encontrar.
class VaultUnlockController<T> {
  VaultUnlockController({
    required SequenceBuffer<T> buffer,
    required List<int> Function(List<T> sequence) encodeSequence,
    required void Function(VaultUnlockAttempt attempt) onAttempt,
    VaultKeyDerivation? keyDerivation,
  })  : _encodeSequence = encodeSequence,
        _keyDerivation = keyDerivation ?? VaultKeyDerivation(),
        _onAttempt = onAttempt {
    _subscription = buffer.onComplete.listen(_handleSequence);
  }

  final List<int> Function(List<T> sequence) _encodeSequence;
  final VaultKeyDerivation _keyDerivation;
  final void Function(VaultUnlockAttempt attempt) _onAttempt;
  late final StreamSubscription<List<T>> _subscription;

  Future<void> _handleSequence(List<T> sequence) async {
    final material = _encodeSequence(sequence);
    final results = await Future.wait([
      _keyDerivation.deriveRevealKey(material),
      _keyDerivation.derivePanicKey(material),
    ]);
    _onAttempt(
      VaultUnlockAttempt(
        revealKey: results[0],
        panicKey: results[1],
      ),
    );
  }

  void dispose() => _subscription.cancel();
}

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/sequence_buffer.dart';
import 'package:dl_news/crypto/secret_trigger/vault_key_derivation.dart';
import 'package:dl_news/crypto/secret_trigger/vault_unlock_controller.dart';

class _InMemoryKeyValueStore implements SecureKeyValueStore {
  final _values = <String, String>{};
  @override
  Future<String?> read(String key) async => _values[key];
  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}

void main() {
  test(
    'sequência completa dispara onAttempt com as duas chaves candidatas',
    () async {
      final buffer = SequenceBuffer<int>(length: 3);
      final derivation = VaultKeyDerivation(storage: _InMemoryKeyValueStore());
      final attempts = <VaultUnlockAttempt>[];

      final controller = VaultUnlockController<int>(
        buffer: buffer,
        encodeSequence: (sequence) => sequence,
        keyDerivation: derivation,
        onAttempt: attempts.add,
      );

      buffer.add(1);
      buffer.add(2);
      buffer.add(3);
      // A derivação é async (Argon2id em isolate) — dá tempo de terminar.
      await Future<void>.delayed(const Duration(seconds: 8));

      expect(attempts, hasLength(1));
      final attempt = attempts.single;
      expect(attempt.revealKey, isNot(attempt.panicKey));

      controller.dispose();
      buffer.dispose();
    },
  );

  test(
    'duas sequências diferentes disparam dois attempts com chaves diferentes',
    () async {
      final buffer = SequenceBuffer<int>(length: 2);
      final derivation = VaultKeyDerivation(storage: _InMemoryKeyValueStore());
      final attempts = <VaultUnlockAttempt>[];

      final controller = VaultUnlockController<int>(
        buffer: buffer,
        encodeSequence: (sequence) => sequence,
        keyDerivation: derivation,
        onAttempt: attempts.add,
      );

      buffer.add(1);
      buffer.add(2);
      await Future<void>.delayed(const Duration(seconds: 8));
      buffer.add(9);
      buffer.add(9);
      await Future<void>.delayed(const Duration(seconds: 8));

      expect(attempts, hasLength(2));
      expect(attempts[0].revealKey, isNot(attempts[1].revealKey));

      controller.dispose();
      buffer.dispose();
    },
  );
}

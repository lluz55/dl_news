import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/vault_key_derivation.dart';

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
  test('a mesma sequência deriva a mesma chave de revelação', () async {
    final storage = _InMemoryKeyValueStore();
    final derivation = VaultKeyDerivation(storage: storage);
    final material = [1, 2, 3, 4];

    final key1 = await derivation.deriveRevealKey(material);
    final key2 = await derivation.deriveRevealKey(material);

    expect(key1, key2);
  });

  test('sequências diferentes derivam chaves diferentes', () async {
    final storage = _InMemoryKeyValueStore();
    final derivation = VaultKeyDerivation(storage: storage);

    final keyA = await derivation.deriveRevealKey([1, 2, 3]);
    final keyB = await derivation.deriveRevealKey([4, 5, 6]);

    expect(keyA, isNot(keyB));
  });

  test(
    'chave de revelação e chave de pânico são diferentes (salts distintos)',
    () async {
      final storage = _InMemoryKeyValueStore();
      final derivation = VaultKeyDerivation(storage: storage);
      final material = [1, 2, 3];

      final revealKey = await derivation.deriveRevealKey(material);
      final panicKey = await derivation.derivePanicKey(material);

      expect(revealKey, isNot(panicKey));
    },
  );

  test('o salt persiste entre instâncias (mesmo storage)', () async {
    final storage = _InMemoryKeyValueStore();
    final material = [1, 2, 3];

    final key1 = await VaultKeyDerivation(
      storage: storage,
    ).deriveRevealKey(material);
    final key2 = await VaultKeyDerivation(
      storage: storage,
    ).deriveRevealKey(material);

    expect(key1, key2);
  });

  test(
      'storages diferentes (salts diferentes) derivam chaves diferentes '
      'mesmo para a mesma sequência', () async {
    final material = [1, 2, 3];

    final key1 = await VaultKeyDerivation(
      storage: _InMemoryKeyValueStore(),
    ).deriveRevealKey(material);
    final key2 = await VaultKeyDerivation(
      storage: _InMemoryKeyValueStore(),
    ).deriveRevealKey(material);

    expect(key1, isNot(key2));
  });
}

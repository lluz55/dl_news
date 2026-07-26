import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/vault_key_derivation.dart';
import 'package:dl_news/data/local/hidden/hidden_database.dart';
import 'package:dl_news/data/local/hidden/panic_canary.dart';
import 'package:dl_news/data/local/hidden/vault_provisioning.dart';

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
  late Directory tempDir;
  late String dbPath;
  late String canaryPath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('vault_provisioning_test');
    dbPath = '${tempDir.path}/db.sqlite';
    canaryPath = '${tempDir.path}/canary.sqlite';
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  const revealMaterial = [1, 2, 3, 4, 5, 6];
  const panicMaterial = [6, 5, 4, 3, 2, 1];

  test('isConfigured é falso antes do setup e verdadeiro depois', () async {
    expect(await VaultProvisioning.isConfigured(path: dbPath), isFalse);

    final provisioning = VaultProvisioning(
      keyDerivation: VaultKeyDerivation(storage: _InMemoryKeyValueStore()),
    );
    await provisioning.setup(
      revealSequenceMaterial: revealMaterial,
      panicSequenceMaterial: panicMaterial,
      hiddenDbPath: dbPath,
      canaryPath: canaryPath,
    );

    expect(await VaultProvisioning.isConfigured(path: dbPath), isTrue);
  });

  test(
      'setup deriva chaves diferentes: reveal abre o banco, panic abre o canário',
      () async {
    final storage = _InMemoryKeyValueStore();
    final derivation = VaultKeyDerivation(storage: storage);
    final provisioning = VaultProvisioning(keyDerivation: derivation);

    await provisioning.setup(
      revealSequenceMaterial: revealMaterial,
      panicSequenceMaterial: panicMaterial,
      hiddenDbPath: dbPath,
      canaryPath: canaryPath,
    );

    final revealKey = await derivation.deriveRevealKey(revealMaterial);
    final panicKey = await derivation.derivePanicKey(panicMaterial);

    final openedDb = await HiddenDatabase.tryOpen(
      cipherKey: revealKey,
      path: dbPath,
    );
    expect(openedDb, isNotNull);
    await openedDb!.close();

    expect(
      await PanicCanary.tryOpen(cipherKey: panicKey, path: canaryPath),
      isTrue,
    );

    final wrongKeyForDb = await derivation.derivePanicKey(revealMaterial);
    expect(
      await HiddenDatabase.tryOpen(cipherKey: wrongKeyForDb, path: dbPath),
      isNull,
    );
  });
}

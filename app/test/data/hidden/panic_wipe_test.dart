import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/vault_key_derivation.dart';
import 'package:dl_news/data/local/hidden/hidden_database.dart';
import 'package:dl_news/data/local/hidden/panic_canary.dart';
import 'package:dl_news/data/local/hidden/panic_wipe.dart';

class _InMemoryKeyValueStore implements SecureKeyValueStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late Directory tempDir;
  late String dbPath;
  late String canaryPath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('panic_wipe_test');
    dbPath = '${tempDir.path}/db.sqlite';
    canaryPath = '${tempDir.path}/canary.sqlite';
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  const revealKey = [1, 2, 3, 4, 5, 6, 7, 8];
  const panicKey = [8, 7, 6, 5, 4, 3, 2, 1];

  test('wipe apaga os dois arquivos e limpa os dois salts', () async {
    final storage = _InMemoryKeyValueStore();
    storage.values['aux_data_a'] = 'salt-a';
    storage.values['aux_data_b'] = 'salt-b';

    final created = await HiddenDatabase.setup(
      cipherKey: revealKey,
      path: dbPath,
    );
    await created.close();
    await PanicCanary.setup(cipherKey: panicKey, path: canaryPath);

    expect(File(dbPath).existsSync(), isTrue);
    expect(File(canaryPath).existsSync(), isTrue);

    final wipe = PanicWipe(keyDerivation: VaultKeyDerivation(storage: storage));
    await wipe.wipe(hiddenDbPath: dbPath, canaryPath: canaryPath);

    expect(File(dbPath).existsSync(), isFalse);
    expect(File(canaryPath).existsSync(), isFalse);
    expect(storage.values, isEmpty);
  });

  test('wipe não lança se os arquivos já não existirem', () async {
    final wipe = PanicWipe(
      keyDerivation: VaultKeyDerivation(storage: _InMemoryKeyValueStore()),
    );

    await wipe.wipe(hiddenDbPath: dbPath, canaryPath: canaryPath);
  });
}

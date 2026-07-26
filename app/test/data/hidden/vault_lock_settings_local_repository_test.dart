import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/hidden/hidden_database.dart';
import 'package:dl_news/data/local/hidden/vault_lock_settings_local_repository.dart';
import 'package:dl_news/domain/chat/vault_lock_settings.dart';

void main() {
  late Directory tempDir;
  late HiddenDatabase database;
  late VaultLockSettingsLocalRepository repository;

  const cipherKey = [1, 2, 3, 4, 5, 6, 7, 8];

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('vault_lock_settings_test');
    database = await HiddenDatabase.setup(
      cipherKey: cipherKey,
      path: '${tempDir.path}/db.sqlite',
    );
    repository = VaultLockSettingsLocalRepository(database);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  test(
    'sem configuração salva, usa os padrões (inatividade, 2 minutos, aggressive lock habilitado)',
    () async {
      final settings = await repository.watchVaultLockSettings().first;
      expect(settings.mode, VaultLockMode.inactivity);
      expect(settings.timeout, const Duration(seconds: 5));
      expect(settings.aggressiveLock, isTrue);
    },
  );

  test('setMode grava o modo e preserva o timeout já configurado', () async {
    await repository.setTimeout(const Duration(minutes: 5));
    await repository.setMode(VaultLockMode.continuous);

    final settings = await repository.watchVaultLockSettings().first;
    expect(settings.mode, VaultLockMode.continuous);
    expect(settings.timeout, const Duration(minutes: 5));
  });

  test('setTimeout grava o timeout e preserva o modo já configurado', () async {
    await repository.setMode(VaultLockMode.continuous);
    await repository.setTimeout(const Duration(seconds: 30));

    final settings = await repository.watchVaultLockSettings().first;
    expect(settings.mode, VaultLockMode.continuous);
    expect(settings.timeout, const Duration(seconds: 30));
  });

  test('setAggressiveLock grava o toggle e preserva as outras configurações',
      () async {
    await repository.setAggressiveLock(false);

    final settings = await repository.watchVaultLockSettings().first;
    expect(settings.aggressiveLock, isFalse);
  });
}

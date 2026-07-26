import '../../../domain/chat/vault_lock_settings.dart';
import 'hidden_database.dart';

const _settingsRowId = 'app';

/// Implementação do [VaultLockSettingsRepository] sobre o [HiddenDatabase]
/// — mesmo tratamento de [RelaySettingsLocalRepository]: única camada que
/// sabe falar SQL para esta configuração, guardada cifrada dentro do baú.
class VaultLockSettingsLocalRepository implements VaultLockSettingsRepository {
  VaultLockSettingsLocalRepository(this._db);

  final HiddenDatabase _db;

  @override
  Stream<VaultLockSettings> watchVaultLockSettings() {
    return _db.crdt
        .watch(
      'SELECT mode, timeout_seconds, aggressive_lock FROM vault_lock_settings WHERE id = ?1',
      () => [_settingsRowId],
    )
        .map((rows) {
      if (rows.isEmpty) return VaultLockSettings.defaults;
      final row = rows.single;
      return VaultLockSettings(
        mode: VaultLockMode.values.firstWhere(
          (mode) => mode.name == row['mode'],
          orElse: () => VaultLockMode.inactivity,
        ),
        timeout: Duration(seconds: row['timeout_seconds'] as int),
        aggressiveLock: row['aggressive_lock'] as int == 1,
      );
    });
  }

  @override
  Future<void> setMode(VaultLockMode mode) => _upsert('mode', mode.name);

  @override
  Future<void> setTimeout(Duration timeout) =>
      _upsert('timeout_seconds', timeout.inSeconds);

  @override
  Future<void> setAggressiveLock(bool enabled) =>
      _upsert('aggressive_lock', enabled ? 1 : 0);

  /// Cada chamada só toca a própria coluna — a outra fica com o `DEFAULT`
  /// da tabela na primeira inserção, ou com o valor já gravado numa
  /// atualização.
  Future<void> _upsert(String column, Object? value) {
    return _db.crdt.execute(
      '''
      INSERT INTO vault_lock_settings (id, $column) VALUES (?1, ?2)
      ON CONFLICT(id) DO UPDATE SET $column = excluded.$column
      ''',
      [_settingsRowId, value],
    );
  }
}

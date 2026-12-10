import '../../domain/offline/offline_settings.dart';
import 'app_database.dart';

const _rowId = 'app';

class OfflineSettingsLocalRepository implements OfflineSettingsRepository {
  OfflineSettingsLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<OfflineSettings> watchSettings() => _db.crdt
          .watch(
        'SELECT offline_budget_mb, offline_unmetered_only '
        'FROM app_preferences WHERE id = ?1',
        () => [_rowId],
      )
          .map((rows) {
        if (rows.isEmpty) return OfflineSettings.defaults;
        final r = rows.single;
        return OfflineSettings(
          budgetMb: (r['offline_budget_mb'] as int?) ??
              OfflineSettings.defaults.budgetMb,
          unmeteredOnly: (r['offline_unmetered_only'] as int?) != 0,
        );
      });

  @override
  Future<void> setBudgetMb(int mb) => _upsert(
        'offline_budget_mb',
        mb.clamp(OfflineSettings.minBudgetMb, OfflineSettings.maxBudgetMb),
      );

  @override
  Future<void> setUnmeteredOnly(bool value) =>
      _upsert('offline_unmetered_only', value ? 1 : 0);

  Future<void> _upsert(String column, Object? value) => _db.crdt.execute(
        '''
        INSERT INTO app_preferences (id, $column) VALUES (?1, ?2)
        ON CONFLICT(id) DO UPDATE SET $column = excluded.$column
        ''',
        [_rowId, value],
      );
}

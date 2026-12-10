import '../../domain/rss/rss_category.dart';
import '../../domain/rss/rss_settings.dart';
import 'app_database.dart';

const _rowId = 'app';

/// Persiste as categorias RSS habilitadas como JSON na linha única de
/// `app_preferences` (mesmo padrão das demais prefs — sincroniza via CRDT).
class RssSettingsLocalRepository implements RssSettingsRepository {
  RssSettingsLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<RssSettings> watchSettings() {
    return _db.crdt
        .watch(
      'SELECT rss_categories FROM app_preferences WHERE id = ?1',
      () => [_rowId],
    )
        .map((rows) {
      if (rows.isEmpty) return RssSettings.defaults;
      return RssSettings.decode(rows.single['rss_categories'] as String?);
    });
  }

  @override
  Future<void> setEnabledCategories(List<RssCategory> categories) {
    return _db.crdt.execute(
      '''
      INSERT INTO app_preferences (id, rss_categories) VALUES (?1, ?2)
      ON CONFLICT(id) DO UPDATE SET rss_categories = excluded.rss_categories
      ''',
      [_rowId, RssSettings.encode(RssSettings(enabledCategories: categories))],
    );
  }
}

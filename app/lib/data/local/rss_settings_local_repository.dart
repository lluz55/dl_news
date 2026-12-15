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
      'SELECT rss_categories, rss_sources, rss_priority FROM app_preferences WHERE id = ?1',
      () => [_rowId],
    )
        .map((rows) {
      if (rows.isEmpty) return RssSettings.defaults;
      final r = rows.single;
      return RssSettings.decode(r['rss_categories'] as String?).withExtras(
        r['rss_sources'] as String?,
        r['rss_priority'] as String?,
      );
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

  @override
  Future<void> saveExtras(RssSettings settings) => _db.crdt.execute(
        '''
        INSERT INTO app_preferences (id, rss_sources, rss_priority)
        VALUES (?1, ?2, ?3)
        ON CONFLICT(id) DO UPDATE SET
          rss_sources = excluded.rss_sources,
          rss_priority = excluded.rss_priority
        ''',
        [_rowId, settings.encodeSources(), settings.encodePriority()],
      );
}

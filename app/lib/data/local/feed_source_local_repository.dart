import '../../domain/feed_source_settings.dart';
import 'app_database.dart';

const _rowId = 'app';

class FeedSourceLocalRepository implements FeedSourceRepository {
  FeedSourceLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<FeedSourceSettings> watchSettings() {
    return _db.crdt
        .watch(
      'SELECT feed_source, onboarding_completed FROM app_preferences '
      'WHERE id = ?1',
      () => [_rowId],
    )
        .map((rows) {
      if (rows.isEmpty) return FeedSourceSettings.defaults;
      final row = rows.single;
      return FeedSourceSettings(
        feedSource: FeedSourceExtension.fromDb(
          row['feed_source'] as String? ?? 'hn',
        ),
        onboardingCompleted: (row['onboarding_completed'] as int?) != 0,
      );
    });
  }

  @override
  Future<void> setFeedSource(FeedSource source) =>
      _upsert('feed_source', source.dbValue);

  @override
  Future<void> completeOnboarding() => _upsert('onboarding_completed', 1);

  Future<void> _upsert(String column, Object? value) {
    return _db.crdt.execute(
      '''
      INSERT INTO app_preferences (id, $column) VALUES (?1, ?2)
      ON CONFLICT(id) DO UPDATE SET $column = excluded.$column
      ''',
      [_rowId, value],
    );
  }
}

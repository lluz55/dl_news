import '../../domain/rss/rss_schedule.dart';
import 'app_database.dart';

const _rowId = 'app';

/// Persiste a agenda RSS na linha única de `app_preferences`.
class RssScheduleLocalRepository implements RssScheduleRepository {
  RssScheduleLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<RssSchedule> watchSchedule() {
    return _db.crdt
        .watch(
      'SELECT rss_morning_minutes, rss_evening_minutes, rss_last_aggregation '
      'FROM app_preferences WHERE id = ?1',
      () => [_rowId],
    )
        .map((rows) {
      if (rows.isEmpty) return RssSchedule.defaults;
      final row = rows.single;
      final last = row['rss_last_aggregation'] as int?;
      return RssSchedule(
        morningMinutes: row['rss_morning_minutes'] as int? ??
            RssSchedule.defaultMorningMinutes,
        eveningMinutes: row['rss_evening_minutes'] as int? ??
            RssSchedule.defaultEveningMinutes,
        lastAggregation:
            last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
      );
    });
  }

  Future<void> _set(String column, Object value) => _db.crdt.execute(
        'INSERT INTO app_preferences (id, $column) VALUES (?1, ?2) '
        'ON CONFLICT(id) DO UPDATE SET $column = excluded.$column',
        [_rowId, value],
      );

  @override
  Future<void> setMorningMinutes(int minutes) =>
      _set('rss_morning_minutes', minutes);

  @override
  Future<void> setEveningMinutes(int minutes) =>
      _set('rss_evening_minutes', minutes);

  @override
  Future<void> setLastAggregation(DateTime time) =>
      _set('rss_last_aggregation', time.millisecondsSinceEpoch);
}

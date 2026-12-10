import '../../domain/search/search_hit.dart';
import '../../domain/stats/reading_stats.dart';
import 'local_index_database.dart';

/// `read_events` no banco local-only (estatísticas pessoais; nunca sai do
/// dispositivo). Eventos com mais de [retention] são podados na escrita.
class ReadEventsRepository {
  ReadEventsRepository(this._index);

  final LocalIndexDatabase _index;

  static const retention = Duration(days: 400);

  Future<void> record(ReadEvent e) async {
    await _index.db.insert('read_events', {
      'source': e.source.name,
      'item_id': e.itemId,
      'label': e.label,
      'started_at': e.startedAt.millisecondsSinceEpoch,
      'duration_ms': e.duration.inMilliseconds,
    });
    await _index.db.delete(
      'read_events',
      where: 'started_at < ?',
      whereArgs: [
        e.startedAt.subtract(retention).millisecondsSinceEpoch,
      ],
    );
  }

  Future<List<ReadEvent>> all() async {
    final rows = await _index.db.query('read_events', orderBy: 'started_at');
    return [
      for (final r in rows)
        ReadEvent(
          source:
              SearchSource.values.asNameMap()[r['source']] ?? SearchSource.rss,
          itemId: r['item_id']! as String,
          label: r['label']! as String,
          startedAt:
              DateTime.fromMillisecondsSinceEpoch(r['started_at']! as int),
          duration: Duration(milliseconds: r['duration_ms']! as int),
        ),
    ];
  }

  Future<void> clear() => _index.db.delete('read_events');
}

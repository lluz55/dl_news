import '../../domain/rss/rss_category.dart';
import '../../domain/rss/user_feed.dart';
import 'app_database.dart';

/// Feeds do usuário (`user_feeds`, schema v11) — sincronizam via CRDT.
class UserFeedsLocalRepository {
  UserFeedsLocalRepository(this._db);

  final AppDatabase _db;

  static UserFeed _fromRow(Map<String, Object?> r) => UserFeed(
        id: r['id']! as String,
        url: r['url']! as String,
        title: r['title']! as String,
        kind: FeedKind.values.asNameMap()[r['kind']] ?? FeedKind.rss,
        category: RssCategoryExtension.fromDb(r['category']! as String),
        enabled: (r['enabled'] as int? ?? 1) == 1,
      );

  Stream<List<UserFeed>> watchFeeds() => _db.crdt
      .watch(
        'SELECT id, url, title, kind, category, enabled FROM user_feeds '
        'WHERE is_deleted = 0 ORDER BY created_at, id',
      )
      .map((rows) => rows.map(_fromRow).toList(growable: false));

  Future<void> upsert(UserFeed f) => _db.crdt.execute(
        '''
        INSERT INTO user_feeds (id, url, title, kind, category, enabled, created_at)
        VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
        ON CONFLICT(id) DO UPDATE SET
          url = excluded.url, title = excluded.title, kind = excluded.kind,
          category = excluded.category, enabled = excluded.enabled
        ''',
        [
          f.id,
          f.url,
          f.title,
          f.kind.name,
          f.category.dbValue,
          f.enabled ? 1 : 0,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );

  /// Insere só os feeds cuja URL ainda não existe (nem entre [known]).
  /// Retorna quantos entraram.
  Future<int> addNew(List<UserFeed> feeds,
      {Set<String> known = const {}}) async {
    final existing = {
      ...known,
      for (final r in await _db.crdt
          .query('SELECT url FROM user_feeds WHERE is_deleted = 0'))
        r['url']! as String,
    };
    var added = 0;
    for (final f in feeds) {
      if (existing.add(f.url)) {
        await upsert(f);
        added++;
      }
    }
    return added;
  }

  Future<void> setEnabled(String id, bool enabled) => _db.crdt.execute(
        'UPDATE user_feeds SET enabled = ?2 WHERE id = ?1',
        [id, enabled ? 1 : 0],
      );

  Future<void> delete(String id) =>
      _db.crdt.execute('DELETE FROM user_feeds WHERE id = ?1', [id]);
}

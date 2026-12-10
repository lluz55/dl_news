import '../../domain/collections/collection.dart';
import '../../domain/search/search_hit.dart';
import 'app_database.dart';

class CollectionsLocalRepository {
  CollectionsLocalRepository(this._db);

  final AppDatabase _db;

  Stream<List<Collection>> watchCollections() => _db.crdt
      .watch(
        'SELECT id, name FROM collections WHERE is_deleted = 0 '
        'ORDER BY created_at, id',
      )
      .map((rows) => [
            for (final r in rows)
              Collection(id: r['id']! as String, name: r['name']! as String),
          ]);

  Stream<List<CollectionItem>> watchItems(String collectionId) => _db.crdt
      .watch(
        'SELECT collection_id, source, item_id, title, url '
        'FROM collection_items WHERE is_deleted = 0 AND collection_id = ?1 '
        'ORDER BY added_at DESC, id',
        () => [collectionId],
      )
      .map((rows) => rows.map(_item).toList(growable: false));

  /// Ids das coleções que contêm ([source], [itemId]).
  Stream<Set<String>> watchMembership(SearchSource source, String itemId) =>
      _db.crdt
          .watch(
            'SELECT collection_id FROM collection_items '
            'WHERE is_deleted = 0 AND source = ?1 AND item_id = ?2',
            () => [source.name, itemId],
          )
          .map((rows) => {for (final r in rows) r['collection_id']! as String});

  static CollectionItem _item(Map<String, Object?> r) => CollectionItem(
        collectionId: r['collection_id']! as String,
        source:
            SearchSource.values.asNameMap()[r['source']] ?? SearchSource.rss,
        itemId: r['item_id']! as String,
        title: r['title']! as String,
        url: r['url'] as String?,
      );

  Future<void> create(String id, String name) => _db.crdt.execute(
        'INSERT INTO collections (id, name, created_at) VALUES (?1, ?2, ?3) '
        'ON CONFLICT(id) DO UPDATE SET name = excluded.name',
        [id, name.trim(), DateTime.now().millisecondsSinceEpoch],
      );

  Future<void> deleteCollection(String id) async {
    await _db.crdt.execute(
      'DELETE FROM collection_items WHERE collection_id = ?1',
      [id],
    );
    await _db.crdt.execute('DELETE FROM collections WHERE id = ?1', [id]);
  }

  Future<void> add(CollectionItem i) => _db.crdt.execute(
        '''
        INSERT INTO collection_items
          (id, collection_id, source, item_id, title, url, added_at)
        VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
        ON CONFLICT(id) DO UPDATE SET
          title = excluded.title, url = excluded.url, is_deleted = 0
        ''',
        [
          i.rowId,
          i.collectionId,
          i.source.name,
          i.itemId,
          i.title,
          i.url,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );

  Future<void> remove(CollectionItem i) =>
      _db.crdt.execute('DELETE FROM collection_items WHERE id = ?1', [i.rowId]);
}

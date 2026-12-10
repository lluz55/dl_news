import 'local_index_database.dart';

/// Imagens em cache de uma matéria (`offline_assets`, banco local-only:
/// são arquivos deste aparelho — nunca sincronizam).
class OfflineAsset {
  const OfflineAsset({
    required this.articleId,
    required this.url,
    required this.path,
    required this.bytes,
    required this.createdAt,
  });

  final String articleId;
  final String url;
  final String path;
  final int bytes;
  final DateTime createdAt;
}

class OfflineAssetsRepository {
  OfflineAssetsRepository(this._index);

  final LocalIndexDatabase _index;

  Future<void> add(OfflineAsset a) => _index.db.insert('offline_assets', {
        'article_id': a.articleId,
        'url': a.url,
        'path': a.path,
        'bytes': a.bytes,
        'created_at': a.createdAt.millisecondsSinceEpoch,
      });

  Future<List<OfflineAsset>> forArticle(String articleId) async {
    final rows = await _index.db.query(
      'offline_assets',
      where: 'article_id = ?',
      whereArgs: [articleId],
      orderBy: 'id',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<int> totalBytes() async {
    final r = await _index.db
        .rawQuery('SELECT COALESCE(SUM(bytes), 0) AS b FROM offline_assets');
    return (r.first['b'] as int?) ?? 0;
  }

  /// Artigos que já têm imagens em cache (para não baixar de novo).
  Future<Set<String>> cachedArticleIds() async {
    final r = await _index.db
        .rawQuery('SELECT DISTINCT article_id FROM offline_assets');
    return {for (final x in r) x['article_id']! as String};
  }

  /// Assets mais antigos primeiro, excluindo artigos em [protectedIds].
  Future<List<OfflineAsset>> oldestFirst(Set<String> protectedIds) async {
    final rows =
        await _index.db.query('offline_assets', orderBy: 'created_at, id');
    return rows
        .map(_fromRow)
        .where((a) => !protectedIds.contains(a.articleId))
        .toList(growable: false);
  }

  Future<void> deleteByPath(String path) =>
      _index.db.delete('offline_assets', where: 'path = ?', whereArgs: [path]);

  Future<List<OfflineAsset>> all() async =>
      (await _index.db.query('offline_assets')).map(_fromRow).toList();

  Future<void> clear() => _index.db.delete('offline_assets');

  static OfflineAsset _fromRow(Map<String, Object?> r) => OfflineAsset(
        articleId: r['article_id']! as String,
        url: r['url']! as String,
        path: r['path']! as String,
        bytes: r['bytes']! as int,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
      );
}

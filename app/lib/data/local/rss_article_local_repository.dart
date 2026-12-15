import '../../domain/rss/rss_category.dart';
import '../../domain/rss/rss_item.dart';
import 'app_database.dart';

/// Store local dos itens RSS agregados. A UI lê só daqui (SPEC §11); a rede
/// só é tocada pelo agregador e pelo carregamento do conteúdo da matéria.
class RssArticleLocalRepository {
  RssArticleLocalRepository(this._db);

  final AppDatabase _db;

  static const _columns =
      'id, category, source_name, title, published_at, summary, content, saved, '
      'media_url, media_type, duration_seconds, image_url';

  static RssItem _fromRow(Map<String, Object?> row) {
    final published = row['published_at'] as int?;
    return RssItem(
      category: RssCategoryExtension.fromDb(row['category']! as String),
      sourceName: row['source_name']! as String,
      title: row['title']! as String,
      link: row['id']! as String,
      publishedAt: published == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(published, isUtc: true),
      summary: row['summary'] as String?,
      content: row['content'] as String?,
      saved: (row['saved'] as int? ?? 0) == 1,
      mediaUrl: row['media_url'] as String?,
      mediaType: row['media_type'] as String?,
      durationSeconds: row['duration_seconds'] as int?,
      // '' = já procurado na matéria e não encontrado.
      imageUrl: switch (row['image_url'] as String?) {
        '' => null,
        final url => url,
      },
    );
  }

  /// Itens das [categories], mais recentes primeiro (sem data por último).
  Stream<List<RssItem>> watchItems(List<RssCategory> categories) {
    if (categories.isEmpty) return Stream.value(const []);
    final placeholders =
        List.generate(categories.length, (i) => '?${i + 1}').join(', ');
    return _db.crdt
        .watch(
          'SELECT $_columns FROM rss_articles '
          'WHERE is_deleted = 0 AND shared = 0 AND category IN ($placeholders) '
          'ORDER BY published_at IS NULL, published_at DESC, fetched_at DESC',
          () => [for (final c in categories) c.dbValue],
        )
        .map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  Future<Set<String>> allIds() async {
    final rows = await _db.crdt
        .query('SELECT id FROM rss_articles WHERE is_deleted = 0');
    return {for (final r in rows) r['id']! as String};
  }

  Stream<List<RssItem>> watchSaved() => _db.crdt
      .watch(
        'SELECT $_columns FROM rss_articles '
        'WHERE is_deleted = 0 AND saved = 1 '
        'ORDER BY published_at IS NULL, published_at DESC',
      )
      .map((rows) => rows.map(_fromRow).toList(growable: false));

  Stream<RssItem?> watchItem(String id) => _db.crdt
      .watch(
        'SELECT $_columns FROM rss_articles WHERE is_deleted = 0 AND id = ?1',
        () => [id],
      )
      .map((rows) => rows.isEmpty ? null : _fromRow(rows.first));

  /// Insere/atualiza metadados, preservando `content` e `saved` existentes.
  Future<void> upsertAll(List<RssItem> items, DateTime fetchedAt) async {
    if (items.isEmpty) return;
    await _db.crdt.transaction((txn) async {
      for (final item in items) {
        await txn.execute(
          '''
          INSERT INTO rss_articles
            (id, category, source_name, title, published_at, summary, fetched_at,
             media_url, media_type, duration_seconds, image_url)
          VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
          ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            summary = excluded.summary,
            published_at = excluded.published_at,
            media_url = excluded.media_url,
            media_type = excluded.media_type,
            duration_seconds = excluded.duration_seconds,
            image_url = COALESCE(excluded.image_url, rss_articles.image_url),
            fetched_at = excluded.fetched_at
          ''',
          [
            item.link,
            item.category.dbValue,
            item.sourceName,
            item.title,
            item.publishedAt?.millisecondsSinceEpoch,
            item.summary,
            fetchedAt.millisecondsSinceEpoch,
            item.mediaUrl,
            item.mediaType,
            item.durationSeconds,
            item.imageUrl,
          ],
        );
      }
    });
  }

  /// Links de itens cuja capa ainda não foi procurada, mais novos primeiro.
  Future<List<String>> idsWithoutImage(int limit) async {
    final rows = await _db.crdt.query(
      'SELECT id FROM rss_articles WHERE is_deleted = 0 AND image_url IS NULL '
      'ORDER BY published_at DESC LIMIT ?1',
      [limit],
    );
    return [for (final r in rows) r['id']! as String];
  }

  Future<void> setImage(String id, String url) => _db.crdt.execute(
        'UPDATE rss_articles SET image_url = ?2 WHERE id = ?1',
        [id, url],
      );

  /// Link recebido pelo "Compartilhar": entra já salvo, só visível em Salvos.
  Future<void> upsertShared(String url, DateTime now) => _db.crdt.execute(
        '''
        INSERT INTO rss_articles
          (id, category, source_name, title, published_at, summary, fetched_at,
           saved, shared)
        VALUES (?1, ?2, ?3, ?4, NULL, NULL, ?5, 1, 1)
        ON CONFLICT(id) DO UPDATE SET saved = 1
        ''',
        [
          url,
          RssCategory.brasil.dbValue,
          Uri.tryParse(url)?.host ?? url,
          url,
          now.millisecondsSinceEpoch,
        ],
      );

  Future<void> setTitle(String id, String title) => _db.crdt.execute(
        'UPDATE rss_articles SET title = ?2 WHERE id = ?1',
        [id, title],
      );

  Future<void> setSaved(String id, bool saved) => _db.crdt.execute(
        'UPDATE rss_articles SET saved = ?2 WHERE id = ?1',
        [id, saved ? 1 : 0],
      );

  Future<void> setContent(String id, String content) => _db.crdt.execute(
        'UPDATE rss_articles SET content = ?2 WHERE id = ?1',
        [id, content],
      );

  /// Remove itens não salvos buscados antes de [before].
  Future<void> pruneUnsaved(DateTime before) => _db.crdt.execute(
        'DELETE FROM rss_articles WHERE saved = 0 AND fetched_at < ?1',
        [before.millisecondsSinceEpoch],
      );
}

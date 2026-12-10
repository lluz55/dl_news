import '../../domain/dedupe/dedupe.dart';
import '../../domain/search/search_hit.dart';
import '../../domain/tags/auto_tags.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show ConflictAlgorithm, DatabaseExecutor;

import 'local_index_database.dart';

/// Índice de busca full-text local (derivado; nunca sincroniza). FTS5 quando
/// disponível; senão `LIKE` sobre a mesma tabela.
class SearchIndexRepository {
  SearchIndexRepository(this._index);

  final LocalIndexDatabase _index;

  static const maxResults = 50;

  /// Tokens alfanuméricos da consulta do usuário (descarta sintaxe FTS).
  static List<String> tokenize(String query) =>
      RegExp(r'[\p{L}\p{N}]+', unicode: true)
          .allMatches(query)
          .map((m) => m.group(0)!)
          .toList(growable: false);

  /// Consulta FTS5 segura: cada termo vira prefixo entre aspas, AND implícito.
  static String? toMatchQuery(String query) {
    final tokens = tokenize(query);
    if (tokens.isEmpty) return null;
    return tokens.map((t) => '"$t"*').join(' ');
  }

  Future<void> upsert(List<SearchDoc> docs) async {
    if (docs.isEmpty) return;
    await _index.db.transaction((txn) async {
      for (final d in docs) {
        final existed = (await txn.rawQuery(
          'SELECT 1 FROM item_links WHERE source = ?1 AND item_id = ?2',
          [d.source.name, d.itemId],
        ))
            .isNotEmpty;
        await txn.delete(
          'search_docs',
          where: 'source = ? AND item_id = ?',
          whereArgs: [d.source.name, d.itemId],
        );
        await txn.insert('search_docs', {
          'title': d.title,
          'body': d.body,
          'source': d.source.name,
          'item_id': d.itemId,
        });
        await txn.insert(
          'item_links',
          {
            'source': d.source.name,
            'item_id': d.itemId,
            'title': d.title,
            'label': d.label,
            'url': d.url,
            'canonical': canonicalUrl(d.url),
            'day': _epochDay(d.publishedAt ?? DateTime.now()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        if (!existed) await _tagNewDoc(txn, d);
      }
    });
  }

  Future<void> remove(SearchSource source, Iterable<String> itemIds) async {
    await _index.db.transaction((txn) async {
      for (final id in itemIds) {
        await txn.delete(
          'search_docs',
          where: 'source = ? AND item_id = ?',
          whereArgs: [source.name, id],
        );
        await txn.delete(
          'item_links',
          where: 'source = ? AND item_id = ?',
          whereArgs: [source.name, id],
        );
        await txn.delete(
          'item_tags',
          where: 'source = ? AND item_id = ?',
          whereArgs: [source.name, id],
        );
      }
    });
  }

  /// Tags automáticas (TF-IDF local) de um documento novo + atualização do
  /// df do corpus. Só roda na 1ª vez que o item é visto (df conta docs).
  Future<void> _tagNewDoc(DatabaseExecutor txn, SearchDoc d) async {
    final terms = termFrequencies(d.title, d.body)
        .keys
        .where((t) => t.length >= 5 && !RegExp(r'^\d+$').hasMatch(t))
        .toList();
    if (terms.isEmpty) return;
    final docCount =
        (await txn.rawQuery('SELECT count(*) AS c FROM item_links')).first['c']!
            as int;
    final marks = List.filled(terms.length, '?').join(',');
    final dfRows = await txn.rawQuery(
      'SELECT term, df FROM term_df WHERE term IN ($marks)',
      terms,
    );
    final df = {for (final r in dfRows) r['term']! as String: r['df']! as int};
    final tags = autoTags(d.title, d.body, df: df, docCount: docCount);
    for (final t in tags) {
      await txn.insert(
        'item_tags',
        {'source': d.source.name, 'item_id': d.itemId, 'tag': t},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    for (final t in terms) {
      await txn.rawInsert(
        'INSERT INTO term_df (term, df) VALUES (?1, 1) '
        'ON CONFLICT(term) DO UPDATE SET df = df + 1',
        [t],
      );
    }
  }

  /// Tags automáticas de um item.
  Future<List<String>> tagsOf(SearchSource source, String itemId) async {
    final rows = await _index.db.query(
      'item_tags',
      columns: ['tag'],
      where: 'source = ? AND item_id = ?',
      whereArgs: [source.name, itemId],
      orderBy: 'tag',
    );
    return [for (final r in rows) r['tag']! as String];
  }

  /// Itens (do índice) que têm a tag [tag].
  Future<List<({SearchSource source, String itemId, String title})>>
      itemsWithTag(
    String tag,
  ) async {
    final rows = await _index.db.rawQuery(
      'SELECT l.source, l.item_id, l.title FROM item_tags t '
      'JOIN item_links l ON l.source = t.source AND l.item_id = t.item_id '
      'WHERE t.tag = ?1 ORDER BY l.day DESC LIMIT 100',
      [tag],
    );
    return [
      for (final r in rows)
        (
          source: SearchSource.values.byName(r['source']! as String),
          itemId: r['item_id']! as String,
          title: r['title']! as String,
        ),
    ];
  }

  /// Tags mais frequentes do corpus (para a tela de tags).
  Future<List<({String tag, int count})>> topTags({int limit = 40}) async {
    final rows = await _index.db.rawQuery(
      'SELECT tag, count(*) c FROM item_tags GROUP BY tag '
      'ORDER BY c DESC, tag LIMIT ?1',
      [limit],
    );
    return [
      for (final r in rows) (tag: r['tag']! as String, count: r['c']! as int)
    ];
  }

  static int _epochDay(DateTime d) =>
      d.toUtc().millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

  /// Itens já vistos que parecem o mesmo que ([source], [itemId]): mesma URL
  /// canônica (qualquer dia) ou título muito parecido no mesmo dia.
  Future<List<DedupeItem>> relatedTo(SearchSource source, String itemId) async {
    final own = await _index.db.query(
      'item_links',
      where: 'source = ? AND item_id = ?',
      whereArgs: [source.name, itemId],
    );
    if (own.isEmpty) return const [];
    final me = _linkToItem(own.first);
    final canonical = own.first['canonical'] as String?;
    final rows = await _index.db.query(
      'item_links',
      where: '(day = ? OR (canonical IS NOT NULL AND canonical = ?)) '
          'AND NOT (source = ? AND item_id = ?)',
      whereArgs: [me.day, canonical, source.name, itemId],
    );
    return [
      for (final r in rows)
        if (areDuplicates(me, _linkToItem(r))) _linkToItem(r),
    ];
  }

  static DedupeItem _linkToItem(Map<String, Object?> r) => DedupeItem(
        source: SearchSource.values.byName(r['source']! as String),
        id: r['item_id']! as String,
        title: r['title']! as String,
        url: r['url'] as String?,
        day: r['day']! as int,
      );

  /// Itens vistos desde [sinceDay] (epoch day UTC), para o digest.
  Future<
      List<
          ({
            SearchSource source,
            String itemId,
            String title,
            String label,
            String? url,
            int day
          })>> linksSince(int sinceDay) async {
    final rows = await _index.db.query(
      'item_links',
      where: 'day >= ?',
      whereArgs: [sinceDay],
      orderBy: 'day DESC',
    );
    return [
      for (final r in rows)
        (
          source: SearchSource.values.byName(r['source']! as String),
          itemId: r['item_id']! as String,
          title: r['title']! as String,
          label: r['label']! as String,
          url: r['url'] as String?,
          day: r['day']! as int,
        ),
    ];
  }

  Future<Set<String>> idsFor(SearchSource source) async {
    final rows = await _index.db.rawQuery(
      'SELECT item_id FROM search_docs WHERE source = ?1',
      [source.name],
    );
    return {for (final r in rows) r['item_id']! as String};
  }

  Future<int> count() async {
    final r = await _index.db.rawQuery('SELECT count(*) c FROM search_docs');
    return (r.first['c'] as int?) ?? 0;
  }

  Future<List<SearchHit>> search(String query) async {
    final tokens = tokenize(query);
    if (tokens.isEmpty) return const [];
    final rows =
        _index.hasFts ? await _ftsQuery(tokens) : await _likeQuery(tokens);
    return rows
        .map((r) => SearchHit(
              source: SearchSource.values.byName(r['source']! as String),
              itemId: r['item_id']! as String,
              title: (r['title'] as String?) ?? '',
              snippet: (r['snippet'] as String?) ?? '',
            ))
        .toList(growable: false);
  }

  Future<List<Map<String, Object?>>> _ftsQuery(List<String> tokens) =>
      _index.db.rawQuery(
        "SELECT source, item_id, title, snippet(search_docs, 1, '', '', '…', 16) AS snippet "
        'FROM search_docs WHERE search_docs MATCH ?1 ORDER BY rank LIMIT $maxResults',
        [toMatchQuery(tokens.join(' '))],
      );

  Future<List<Map<String, Object?>>> _likeQuery(List<String> tokens) async {
    final where = List.generate(
      tokens.length,
      (i) => '(title LIKE ?${i + 1} OR body LIKE ?${i + 1})',
    ).join(' AND ');
    final rows = await _index.db.rawQuery(
      'SELECT source, item_id, title, substr(body, 1, 160) AS snippet '
      'FROM search_docs WHERE $where LIMIT $maxResults',
      [for (final t in tokens) '%$t%'],
    );
    return rows;
  }
}

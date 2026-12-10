import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/local_index_database.dart';
import '../../data/local/search_index_repository.dart';
import '../../data/providers.dart';
import 'search_hit.dart';

/// Banco local-only de dados derivados; sobrescrito em `main()`. `null`
/// (padrão, e Web) = features derivadas desligadas/degradadas.
final localIndexDatabaseProvider = Provider<LocalIndexDatabase?>((ref) => null);

final searchIndexRepositoryProvider = Provider<SearchIndexRepository?>((ref) {
  final index = ref.watch(localIndexDatabaseProvider);
  return index == null ? null : SearchIndexRepository(index);
});

/// Alimenta o índice sem nunca quebrar o fluxo de quem chama (falha de
/// índice é silenciosa: a busca é conveniência, não dado primário).
class SearchIndexer {
  SearchIndexer(this._repo);

  final SearchIndexRepository? _repo;

  Future<void> index(List<SearchDoc> docs) async {
    try {
      await _repo?.upsert(docs);
    } catch (_) {}
  }

  /// Remove do índice RSS o que não existe mais no store (poda).
  Future<void> reconcileRss(Set<String> existingIds) async {
    try {
      final repo = _repo;
      if (repo == null) return;
      final indexed = await repo.idsFor(SearchSource.rss);
      await repo.remove(SearchSource.rss, indexed.difference(existingIds));
    } catch (_) {}
  }
}

final searchIndexerProvider = Provider<SearchIndexer>(
    (ref) => SearchIndexer(ref.watch(searchIndexRepositoryProvider)));

/// Resultados da busca para [query] (vazio → lista vazia). Sem índice (Web),
/// cai para `LIKE` nos itens RSS do store principal.
final searchResultsProvider = FutureProvider.autoDispose
    .family<List<SearchHit>, String>((ref, query) async {
  final repo = ref.watch(searchIndexRepositoryProvider);
  if (repo != null) return repo.search(query);
  final tokens = SearchIndexRepository.tokenize(query);
  if (tokens.isEmpty) return const [];
  final db = ref.watch(appDatabaseProvider);
  final where = List.generate(
    tokens.length,
    (i) => '(title LIKE ?${i + 1} OR summary LIKE ?${i + 1})',
  ).join(' AND ');
  final rows = await db.crdt.query(
    'SELECT id, title, summary FROM rss_articles '
    'WHERE is_deleted = 0 AND $where LIMIT ${SearchIndexRepository.maxResults}',
    [for (final t in tokens) '%$t%'],
  );
  return [
    for (final r in rows)
      SearchHit(
        source: SearchSource.rss,
        itemId: r['id']! as String,
        title: r['title']! as String,
        snippet: (r['summary'] as String?) ?? '',
      ),
  ];
});

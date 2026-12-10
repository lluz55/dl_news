/// Fonte de um resultado de busca.
enum SearchSource { rss, hn, tabnews }

/// Documento a indexar (título + corpo curto/texto extraído).
class SearchDoc {
  const SearchDoc({
    required this.source,
    required this.itemId,
    required this.title,
    this.body = '',
    this.url,
    this.publishedAt,
    this.label = '',
  });

  final SearchSource source;

  /// rss: link; hn: id; tabnews: `username/slug`.
  final String itemId;
  final String title;
  final String body;

  /// URL externa do item (rss: o próprio link) — usada na deduplicação.
  final String? url;
  final DateTime? publishedAt;

  /// Rótulo da fonte (nome do feed RSS, "Hacker News"…) — ranking/digest.
  final String label;
}

class SearchHit {
  const SearchHit({
    required this.source,
    required this.itemId,
    required this.title,
    required this.snippet,
  });

  final SearchSource source;
  final String itemId;
  final String title;
  final String snippet;

  /// Rota do app para abrir o item.
  String get location => switch (source) {
        SearchSource.rss =>
          '/stories/rss?id=${Uri.encodeQueryComponent(itemId)}',
        SearchSource.hn => '/stories/$itemId',
        SearchSource.tabnews => '/stories/tabnews/$itemId',
      };
}

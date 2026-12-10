import '../search/search_hit.dart';

/// Coleção manual de itens (tags do usuário, roadmap #11). Sincroniza.
class Collection {
  const Collection({required this.id, required this.name});

  final String id;
  final String name;
}

class CollectionItem {
  const CollectionItem({
    required this.collectionId,
    required this.source,
    required this.itemId,
    required this.title,
    this.url,
  });

  final String collectionId;
  final SearchSource source;
  final String itemId;
  final String title;
  final String? url;

  /// Chave estável (também é o `id` da linha → um item entra uma vez por
  /// coleção, e a remoção em outro dispositivo converge via tombstone).
  String get rowId => '$collectionId|${source.name}|$itemId';

  String get location => SearchHit(
        source: source,
        itemId: itemId,
        title: title,
        snippet: '',
      ).location;
}

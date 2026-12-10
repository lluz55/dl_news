import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../search/search_hit.dart';
import '../search/search_providers.dart';
import 'dedupe.dart';

typedef ItemRef = ({SearchSource source, String id});

/// Outros lugares onde a mesma notícia apareceu (índice local; sem rede).
final relatedItemsProvider =
    FutureProvider.autoDispose.family<List<DedupeItem>, ItemRef>(
  (ref, item) async {
    final repo = ref.watch(searchIndexRepositoryProvider);
    if (repo == null) return const [];
    return repo.relatedTo(item.source, item.id);
  },
);

/// Colapsa duplicatas dentro de uma lista de itens (mantém o primeiro de
/// cada grupo — a lista já vem ordenada). Agrupamento em isolate (compute).
Future<List<T>> collapseDuplicates<T>(
  List<T> items,
  DedupeItem Function(T) toDedupe,
) async {
  if (items.length < 2) return items;
  final dedupe = [for (final i in items) toDedupe(i)];
  final groups = await compute(groupDuplicateIndices, dedupe);
  if (groups.isEmpty) return items;
  final hidden = {
    for (final g in groups) ...g.skip(1),
  };
  return [
    for (var i = 0; i < items.length; i++)
      if (!hidden.contains(i)) items[i],
  ];
}

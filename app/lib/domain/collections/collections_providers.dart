import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/collections_local_repository.dart';
import '../../data/providers.dart';
import '../search/search_hit.dart';
import '../search/search_providers.dart';
import 'collection.dart';

final collectionsRepositoryProvider = Provider<CollectionsLocalRepository>(
  (ref) => CollectionsLocalRepository(ref.watch(appDatabaseProvider)),
);

final collectionsProvider = StreamProvider<List<Collection>>(
  (ref) => ref.watch(collectionsRepositoryProvider).watchCollections(),
);

final collectionItemsProvider =
    StreamProvider.family<List<CollectionItem>, String>(
  (ref, id) => ref.watch(collectionsRepositoryProvider).watchItems(id),
);

typedef ItemKey = ({SearchSource source, String id});

final collectionMembershipProvider =
    StreamProvider.family<Set<String>, ItemKey>(
  (ref, k) =>
      ref.watch(collectionsRepositoryProvider).watchMembership(k.source, k.id),
);

/// Tags automáticas do item (índice local; TF-IDF).
final itemTagsProvider =
    FutureProvider.autoDispose.family<List<String>, ItemKey>((ref, k) async {
  final repo = ref.watch(searchIndexRepositoryProvider);
  return repo == null ? const [] : repo.tagsOf(k.source, k.id);
});

final topTagsProvider =
    FutureProvider.autoDispose<List<({String tag, int count})>>((ref) async {
  final repo = ref.watch(searchIndexRepositoryProvider);
  return repo == null ? const [] : repo.topTags();
});

final tagItemsProvider = FutureProvider.autoDispose
    .family<List<({SearchSource source, String itemId, String title})>, String>(
        (ref, tag) async {
  final repo = ref.watch(searchIndexRepositoryProvider);
  return repo == null ? const [] : repo.itemsWithTag(tag);
});

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/story_state_local_repository.dart';
import '../../data/providers.dart';
import '../../data/remote/hn_api_client.dart';
import 'comment.dart';
import 'story.dart';
import 'story_state_repository.dart';

/// Quantas top stories buscar de uma vez (SPEC de performance: evita buscar
/// as ~500 ids que a API retorna e disparar centenas de requests em paralelo
/// de uma vez só).
const storyPageSize = 30;

final hnApiClientProvider = Provider<HnApiClient>((ref) {
  final client = HnApiClient();
  ref.onDispose(client.close);
  return client;
});

/// Ids das top stories atuais — `ref.refresh(topStoryIdsProvider)` (pull-
/// to-refresh) busca a lista de novo; o conteúdo de cada story
/// ([storyProvider]) é cacheado à parte pelo próprio Riverpod por id, então
/// um refresh da lista não rebusca stories que não mudaram de posição.
final topStoryIdsProvider = FutureProvider<List<int>>((ref) async {
  final ids = await ref.watch(hnApiClientProvider).fetchTopStoryIds();
  return ids.take(storyPageSize).toList(growable: false);
});

final storyProvider = FutureProvider.family<Story, int>((ref, id) async {
  final json = await ref.watch(hnApiClientProvider).fetchItem(id);
  if (json == null) {
    throw HnApiException('story $id não existe (mais)');
  }
  return Story.fromJson(json);
});

final commentProvider = FutureProvider.family<Comment, int>((ref, id) async {
  final json = await ref.watch(hnApiClientProvider).fetchItem(id);
  if (json == null) return Comment.removed(id);
  return Comment.fromJson(json);
});

final storyStateRepositoryProvider = Provider<StoryStateRepository>(
  (ref) => StoryStateLocalRepository(ref.watch(appDatabaseProvider)),
);

final readIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(storyStateRepositoryProvider).watchReadIds(),
);

final favoriteIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(storyStateRepositoryProvider).watchFavoriteIds(),
);

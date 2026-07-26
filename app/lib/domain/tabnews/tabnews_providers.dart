import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/tabnews_api_client.dart';
import 'comment.dart';
import 'post.dart';

const tabnewsPageSize = 30;

final tabnewsApiClientProvider = Provider<TabNewsApiClient>((ref) {
  final client = TabNewsApiClient();
  ref.onDispose(client.close);
  return client;
});

final tabnewsNewContentsProvider =
    FutureProvider<List<TabNewsPost>>((ref) async {
  final jsonList = await ref.watch(tabnewsApiClientProvider).fetchContents();
  return jsonList.map((json) => TabNewsPost.fromJson(json)).toList();
});

final tabnewsPostProvider =
    FutureProvider.family<TabNewsPost, ({String username, String slug})>(
  (ref, params) async {
    final json = await ref.watch(tabnewsApiClientProvider).fetchPost(
          params.username,
          params.slug,
        );
    return TabNewsPost.fromJson(json);
  },
);

final tabnewsCommentsProvider = FutureProvider.family<List<TabNewsComment>,
    ({String username, String slug})>(
  (ref, params) async {
    final jsonList = await ref.watch(tabnewsApiClientProvider).fetchChildren(
          params.username,
          params.slug,
        );
    return jsonList.map((json) => TabNewsComment.fromJson(json)).toList();
  },
);

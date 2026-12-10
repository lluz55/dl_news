import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/tabnews_api_client.dart';
import '../rules/feed_rule.dart';
import '../rules/rules_providers.dart';
import '../search/search_hit.dart';
import '../search/search_providers.dart';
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
  final posts = jsonList.map((json) => TabNewsPost.fromJson(json)).toList();
  unawaited(ref.read(searchIndexerProvider).index([
    for (final p in posts)
      SearchDoc(
        source: SearchSource.tabnews,
        itemId: '${p.ownerUsername}/${p.slug}',
        title: p.title,
        body: [p.urlHost, p.ownerUsername].whereType<String>().join(' '),
        url: p.sourceUrl,
        publishedAt: p.publishedAt,
        label: 'TabNews',
      ),
  ]));
  return posts;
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

/// Posts do TabNews já filtrados pelas regras do usuário (mute/minScore) e
/// com destacados primeiro. Mudar regras não refaz a requisição.
final tabnewsVisiblePostsProvider =
    Provider<AsyncValue<List<TabNewsPost>>>((ref) {
  final rules = watchRules(ref);
  return ref.watch(tabnewsNewContentsProvider).whenData(
        (posts) => FeedRuleEngine.apply(
          posts,
          rules,
          source: SearchSource.tabnews,
          title: (p) => p.title,
          score: (p) => p.tabcoins,
        ),
      );
});

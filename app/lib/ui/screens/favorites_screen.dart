import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/hn/hn_providers.dart';
import '../../domain/tabnews/tabnews_providers.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../ui/theme/app_category_colors.dart';
import '../../ui/theme/components/app_radio_group.dart';
import '../../ui/theme/components/app_bottom_sheet.dart';
import 'hn/story_tile.dart';
import 'tabnews/tabnews_post_tile.dart';
import 'rss/rss_item_tile.dart';
import '../../domain/rss/rss_providers.dart';

enum _FavFilter { hn, tabnews, rss }

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  _FavFilter _filter = _FavFilter.hn;
  Set<String>? _lastIds;
  _FavFilter? _lastFilter;
  List<String>? _cachedFiltered;

  List<String> _computeFiltered(Set<String> ids) {
    if (_lastIds == ids && _lastFilter == _filter) {
      return _cachedFiltered ?? [];
    }
    final result = ids.where((id) {
      switch (_filter) {
        case _FavFilter.hn:
          return !id.startsWith('tn:');
        case _FavFilter.tabnews:
          return id.startsWith('tn:');
        case _FavFilter.rss:
          return false;
      }
    }).toList();
    _lastIds = ids;
    _lastFilter = _filter;
    _cachedFiltered = result;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final favoriteIdsAsync = ref.watch(favoriteIdsProvider);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navFavorites),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            tooltip: l10n.favoritesFilterTitle,
            onPressed: () {
              showAppBottomSheet(
                context: context,
                builder: (ctx) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            l10n.favoritesFilterTitle,
                            style:
                                Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppRadioGroup<_FavFilter>(
                          value: _filter,
                          onChanged: (f) {
                            setState(() => _filter = f);
                            Navigator.of(ctx).pop();
                          },
                          options: [
                            AppRadioOption(
                              value: _FavFilter.hn,
                              label: l10n.navStories,
                              icon: Icons.article_outlined,
                              color: ctx.categoryColors.hn.color,
                            ),
                            AppRadioOption(
                              value: _FavFilter.tabnews,
                              label: l10n.navTabNews,
                              icon: Icons.hub_outlined,
                              color: ctx.categoryColors.tabnews.color,
                            ),
                            AppRadioOption(
                              value: _FavFilter.rss,
                              label: l10n.navRss,
                              icon: Icons.rss_feed,
                              color: ctx.categoryColors.rss.color,
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      body: _filter == _FavFilter.rss
          ? const _RssSavedList()
          : favoriteIdsAsync.when(
              data: (ids) {
                if (ids.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bookmark_outline,
                              size: 64,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withAlpha(80)),
                          const SizedBox(height: 16),
                          Text(l10n.favoritesEmptyState,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  )),
                        ],
                      ),
                    ),
                  );
                }
                final filtered = _computeFiltered(ids);
                if (filtered.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bookmark_outline,
                              size: 64,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withAlpha(80)),
                          const SizedBox(height: 16),
                          Text(l10n.favoritesEmptyState,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  )),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final id = filtered[index];
                    if (id.startsWith('tn:')) {
                      final parts = id.substring(3).split('/');
                      if (parts.length != 2) return const SizedBox.shrink();
                      return _TabNewsFavTile(
                        username: parts[0],
                        slug: parts[1],
                      );
                    }
                    final hnId = int.tryParse(id);
                    if (hnId == null) return const SizedBox.shrink();
                    return StoryTile(storyId: hnId);
                  },
                );
              },
              error: (error, stack) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_off_rounded,
                          size: 64,
                          color: Theme.of(context)
                              .colorScheme
                              .error
                              .withAlpha(150)),
                      const SizedBox(height: 16),
                      Text(l10n.feedError(error.toString())),
                    ],
                  ),
                ),
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
            ),
    );
  }
}

class _TabNewsFavTile extends ConsumerWidget {
  const _TabNewsFavTile({
    required this.username,
    required this.slug,
  });

  final String username;
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postAsync = ref.watch(
      tabnewsPostProvider((username: username, slug: slug)),
    );
    return postAsync.when(
      data: (post) => TabNewsPostTile(post: post),
      loading: () => const ListTile(title: LinearProgressIndicator()),
      error: (error, stack) => ListTile(title: Text('$error')),
    );
  }
}

/// Matérias RSS salvas para ler depois (conteúdo guardado offline).
class _RssSavedList extends ConsumerWidget {
  const _RssSavedList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return ref.watch(rssSavedItemsProvider).when(
          data: (items) => items.isEmpty
              ? Center(child: Text(l10n.favoritesEmptyState))
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) => RssItemTile(item: items[i]),
                ),
          error: (e, _) => Center(child: Text(l10n.feedError(e.toString()))),
          loading: () => const Center(child: CircularProgressIndicator()),
        );
  }
}

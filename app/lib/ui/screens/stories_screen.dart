import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/feed_source_settings.dart';
import '../../domain/hn/hn_providers.dart';
import '../../domain/tabnews/tabnews_providers.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../sync/providers.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_status_colors.dart';
import 'hn/story_tile.dart';
import 'tabnews/tabnews_post_tile.dart';

class StoriesScreen extends ConsumerStatefulWidget {
  const StoriesScreen({super.key});

  @override
  ConsumerState<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends ConsumerState<StoriesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    final source =
        ref.read(feedSourceSettingsProvider).valueOrNull?.feedSource ??
            FeedSource.hn;
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: _indexFor(source),
    );
    _tabController.addListener(_onTabChanged);
  }

  int _indexFor(FeedSource source) => source == FeedSource.hn ? 0 : 1;

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    final next = _tabController.index == 0 ? FeedSource.hn : FeedSource.tabnews;
    final current =
        ref.read(feedSourceSettingsProvider).valueOrNull?.feedSource ??
            FeedSource.hn;
    if (next != current) {
      ref.read(feedSourceRepositoryProvider).setFeedSource(next);
    }
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(deviceSyncProvider);
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(feedSourceSettingsProvider).valueOrNull ??
        FeedSourceSettings.defaults;
    final expected = _indexFor(settings.feedSource);
    if (_tabController.index != expected && !_tabController.indexIsChanging) {
      _tabController.animateTo(expected);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navStories),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            const Tab(text: 'HN'),
            Tab(text: l10n.navTabNews),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_outlined),
            tooltip: 'Buscar posts',
            onPressed: () => _showSearchDialog(context, l10n),
          ),
          IconButton(
            icon: const Icon(Icons.info_outlined),
            tooltip: 'Informações do feed',
            onPressed: () => _showFeedInfoDialog(context, l10n),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _HnFeed(ref: ref, l10n: l10n),
          _TabNewsFeed(ref: ref, l10n: l10n),
        ],
      ),
    );
  }

  void _showSearchDialog(BuildContext context, AppLocalizations l10n) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buscar posts'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Digite para buscar...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Busca: ${controller.text}')),
                );
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Buscar'),
          ),
        ],
      ),
    );
  }

  void _showFeedInfoDialog(BuildContext context, AppLocalizations l10n) {
    showDialog(
      context: context,
      builder: (ctx) => const FeedInfoDialog(),
    );
  }
}

class FeedInfoDialog extends ConsumerWidget {
  const FeedInfoDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hnIdsAsync = ref.watch(topStoryIdsProvider);
    final tabnewsPostsAsync = ref.watch(tabnewsNewContentsProvider);

    final hnCount = hnIdsAsync.asData?.value.length ?? 0;
    final tabnewsCount = tabnewsPostsAsync.asData?.value.length ?? 0;

    return AlertDialog(
      title: const Text('Informações do Feed'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoRow(
              icon: Icons.article_outlined,
              label: 'Total de posts',
              value: '${hnCount + tabnewsCount}',
            ),
            _InfoRow(
              icon: Icons.terminal_outlined,
              label: 'Hacker News',
              value: '$hnCount posts',
            ),
            _InfoRow(
              icon: Icons.forum_outlined,
              label: 'TabNews',
              value: '$tabnewsCount posts',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.only(bottom: spacing.xs),
      child: Row(
        children: [
          Icon(icon,
              size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _FeedSkeletonList extends StatelessWidget {
  const _FeedSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: List.generate(12, (_) => const _FeedCardSkeleton()),
    );
  }
}

class _FeedCardSkeleton extends StatelessWidget {
  const _FeedCardSkeleton();

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: 4),
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SkeletonBox(width: 48, height: 56, radius: 8),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SkeletonBox(width: double.infinity, height: 14),
                    SizedBox(height: spacing.sm),
                    const _SkeletonBox(width: 200, height: 12),
                    SizedBox(height: spacing.xs),
                    const _SkeletonBox(width: 140, height: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    required this.width,
    required this.height,
    this.radius = 4,
  });

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 64,
                color: theme.colorScheme.onSurfaceVariant.withAlpha(100)),
            const SizedBox(height: 16),
            Text(
              message,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 64,
              color: context.statusColors.danger.withAlpha(150),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(l10n.actionRetry),
            ),
          ],
        ),
      ),
    );
  }
}

class _HnFeed extends ConsumerWidget {
  const _HnFeed({required this.ref, required this.l10n});

  final WidgetRef ref;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef _) {
    final storyIdsAsync = ref.watch(topStoryIdsProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(topStoryIdsProvider.future),
      child: storyIdsAsync.when(
        data: (ids) {
          if (ids.isEmpty) {
            return ListView(
              children: [
                const SizedBox(height: 120),
                _EmptyState(
                  icon: Icons.inbox_rounded,
                  message: l10n.feedEmptyState,
                ),
              ],
            );
          }
          return ListView.builder(
            itemCount: ids.length,
            itemBuilder: (context, index) => StoryTile(storyId: ids[index]),
          );
        },
        error: (error, stack) => _ErrorState(
          message: l10n.feedError(error.toString()),
          onRetry: () => ref.invalidate(topStoryIdsProvider),
        ),
        loading: () => const _FeedSkeletonList(),
      ),
    );
  }
}

class _TabNewsFeed extends ConsumerWidget {
  const _TabNewsFeed({required this.ref, required this.l10n});

  final WidgetRef ref;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef _) {
    final postsAsync = ref.watch(tabnewsNewContentsProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(tabnewsNewContentsProvider.future),
      child: postsAsync.when(
        data: (posts) {
          if (posts.isEmpty) {
            return ListView(
              children: [
                const SizedBox(height: 120),
                _EmptyState(
                  icon: Icons.inbox_rounded,
                  message: l10n.feedEmptyState,
                ),
              ],
            );
          }
          return ListView.builder(
            itemCount: posts.length,
            itemBuilder: (context, index) =>
                TabNewsPostTile(post: posts[index]),
          );
        },
        error: (error, stack) => _ErrorState(
          message: l10n.feedError(error.toString()),
          onRetry: () => ref.invalidate(tabnewsNewContentsProvider),
        ),
        loading: () => const _FeedSkeletonList(),
      ),
    );
  }
}

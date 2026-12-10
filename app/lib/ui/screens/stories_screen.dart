import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/feed_source_settings.dart';
import '../../domain/hn/hn_providers.dart';
import '../../domain/rss/rss_category.dart';
import '../../domain/rss/rss_providers.dart';
import '../../domain/llm/llm_providers.dart';
import '../../domain/rss/rss_settings.dart';
import '../../domain/rss/rss_sort.dart';
import '../../domain/tabnews/tabnews_providers.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../sync/providers.dart';
import '../../ui/theme/app_category_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_status_colors.dart';
import '../widgets/safe_markdown_body.dart';
import '../share_binding.dart';
import 'hn/story_tile.dart';
import 'rss/rss_item_tile.dart';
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
      length: 3,
      vsync: this,
      initialIndex: _indexFor(source),
    );
    _tabController.addListener(_onTabChanged);
  }

  int _indexFor(FeedSource source) => switch (source) {
        FeedSource.hn => 0,
        FeedSource.tabnews => 1,
        FeedSource.rss => 2,
      };

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    final next = switch (_tabController.index) {
      0 => FeedSource.hn,
      1 => FeedSource.tabnews,
      _ => FeedSource.rss,
    };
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

    final categoryColors = context.categoryColors;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): () =>
            _pasteLink(context, l10n),
      },
      child: Focus(
        autofocus: true,
        child: _buildScaffold(context, l10n, categoryColors),
      ),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    AppLocalizations l10n,
    AppCategoryColors categoryColors,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navStories),
        bottom: TabBar(
          controller: _tabController,
          indicatorSize: TabBarIndicatorSize.tab,
          tabs: [
            Tab(
              icon: Icon(Icons.arrow_upward,
                  size: 18, color: categoryColors.hn.color),
              text: 'HN',
            ),
            Tab(
              icon: Icon(Icons.forum_outlined,
                  size: 18, color: categoryColors.tabnews.color),
              text: l10n.navTabNews,
            ),
            Tab(
              icon: Icon(Icons.rss_feed,
                  size: 18, color: categoryColors.rss.color),
              text: l10n.navRss,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.content_paste_go_outlined),
            tooltip: l10n.sharePasteTooltip,
            onPressed: () => _pasteLink(context, l10n),
          ),
          IconButton(
            icon: const Icon(Icons.search_outlined),
            tooltip: l10n.searchTooltip,
            onPressed: () => context.go('/stories/search'),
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
          _RssFeed(l10n: l10n),
        ],
      ),
    );
  }

  /// Equivalente do share target fora do Android: salva o link da área de
  /// transferência como "ler depois" (botão da barra ou Ctrl+V).
  Future<void> _pasteLink(BuildContext context, AppLocalizations l10n) async {
    final messenger = ScaffoldMessenger.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final ok = await saveSharedText(ref, data?.text);
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.shareNoUrl)));
    }
  }

  void _showFeedInfoDialog(BuildContext context, AppLocalizations l10n) {
    showDialog(
      context: context,
      builder: (ctx) => const FeedInfoDialog(),
    );
  }
}

class FeedInfoDialog extends ConsumerWidget {
  const FeedInfoDialog({super.key});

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
  const _EmptyState({required this.icon, required this.message, this.color});

  final IconData icon;
  final String message;

  /// Cor de destaque do estado vazio (ex.: cor da fonte/categoria). Nulo =
  /// neutro (onSurfaceVariant).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: accent.withAlpha(40),
                shape: BoxShape.circle,
                border: Border.all(color: accent.withAlpha(70), width: 1.5),
              ),
              child: Icon(icon, size: 44, color: accent.withAlpha(200)),
            ),
            const SizedBox(height: 20),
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
                  color: context.categoryColors.hn.color,
                ),
              ],
            );
          }
          return ListView.builder(
            itemCount: ids.length,
            itemBuilder: (context, index) => StoryTile(
              storyId: ids[index],
              rank: index + 1,
            ),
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
    final postsAsync = ref.watch(tabnewsVisiblePostsProvider);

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
                  color: context.categoryColors.tabnews.color,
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

/// Chip de filtro de categoria RSS: selecionado usa a cor da categoria
/// (fundo suave + texto/ícone saturados via `context.categoryColors`);
/// não-selecionado permanece neutro.
class _CategoryFilterChip extends StatelessWidget {
  const _CategoryFilterChip({
    required this.category,
    required this.selected,
    required this.onSelected,
  });

  final RssCategory category;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.categoryColors.rssCategory(category);
    return Padding(
      padding: EdgeInsets.only(right: context.spacing.sm),
      child: FilterChip(
        selected: selected,
        onSelected: (_) => onSelected(),
        avatar: Icon(
          rssCategoryIcon(category),
          size: 16,
          color: selected ? colors.onSoft : colors.color,
        ),
        label: Text(rssCategoryLabel(category, l10n)),
        backgroundColor: colors.soft.withAlpha(60),
        selectedColor: colors.soft,
        checkmarkColor: colors.onSoft,
        labelStyle: TextStyle(
          color: selected ? colors.onSoft : null,
          fontWeight: selected ? FontWeight.w600 : null,
        ),
        side: BorderSide(
          color: selected ? colors.color.withAlpha(120) : Colors.transparent,
        ),
      ),
    );
  }
}

/// Filtro em memória da aba RSS: `null` = "Todas" (usa
/// [rssAllItemsProvider]); caso contrário, a categoria específica. Chips só
/// aparecem p/ categorias habilitadas nas configurações.
/// Cabeçalho da lista RSS: última atualização, ordenação (Recentes /
/// Relevantes / Para você) e o briefing da edição quando a IA gerou um.
class _RssHeader extends ConsumerWidget {
  const _RssHeader({required this.lastAggregation});

  final DateTime? lastAggregation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final sort = ref.watch(rssSortProvider);
    final briefing = ref.watch(latestBriefingProvider).valueOrNull;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: spacing.md, vertical: spacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            lastAggregation == null
                ? l10n.rssNeverAggregated
                : l10n.rssLastAggregation(
                    rssRelativeTime(lastAggregation!, l10n),
                  ),
            style: theme.textTheme.labelSmall,
          ),
          SizedBox(height: spacing.xs),
          Wrap(
            spacing: spacing.sm,
            children: [
              for (final s in RssSort.values)
                ChoiceChip(
                  selected: sort == s,
                  onSelected: (_) =>
                      ref.read(rssSortProvider.notifier).state = s,
                  label: Text(switch (s) {
                    RssSort.recent => l10n.sortRecent,
                    RssSort.relevant => l10n.sortRelevant,
                    RssSort.forYou => l10n.sortForYou,
                  }),
                ),
            ],
          ),
          if (briefing != null)
            Card(
              margin: EdgeInsets.only(top: spacing.sm),
              child: ExpansionTile(
                shape: const Border(),
                leading: const Icon(Icons.auto_awesome_outlined),
                title: Text(
                  briefing.kind == 'morning'
                      ? l10n.aiBriefingMorning
                      : l10n.aiBriefingEvening,
                ),
                childrenPadding: EdgeInsets.all(spacing.md),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SafeMarkdownBody(data: briefing.text, selectable: true)
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RssFeed extends ConsumerStatefulWidget {
  const _RssFeed({required this.l10n});

  final AppLocalizations l10n;

  @override
  ConsumerState<_RssFeed> createState() => _RssFeedState();
}

class _RssFeedState extends ConsumerState<_RssFeed> {
  RssCategory? _selectedCategory;

  Future<void> _refresh() async {
    try {
      await ref.read(rssAggregatorProvider).run();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.l10n.feedError(e.toString()))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final lastAggregation =
        ref.watch(rssScheduleProvider).valueOrNull?.lastAggregation;
    final spacing = context.spacing;
    final enabledCategories =
        ref.watch(rssSettingsProvider).valueOrNull?.enabledCategories ??
            RssSettings.defaults.enabledCategories;

    final itemsAsync = _selectedCategory == null
        ? ref.watch(rssAllItemsProvider)
        : ref.watch(rssItemsForCategoryProvider(_selectedCategory!));

    final showChipBar = enabledCategories.length > 1;

    return Column(
      children: [
        if (showChipBar)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                horizontal: spacing.md,
                vertical: spacing.xs,
              ),
              children: [
                Padding(
                  padding: EdgeInsets.only(right: spacing.sm),
                  child: FilterChip(
                    selected: _selectedCategory == null,
                    onSelected: (_) => setState(() => _selectedCategory = null),
                    label: Text(l10n.rssFilterAll),
                  ),
                ),
                for (final category in enabledCategories)
                  _CategoryFilterChip(
                    category: category,
                    selected: _selectedCategory == category,
                    onSelected: () =>
                        setState(() => _selectedCategory = category),
                  ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: itemsAsync.when(
              data: (rawItems) {
                final items = sortRssItems(
                  rawItems,
                  ref.watch(rssSortProvider),
                  llmScores:
                      ref.watch(llmRssScoresProvider).valueOrNull ?? const {},
                  model: ref.watch(rankModelProvider).valueOrNull,
                );
                if (items.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 120),
                      _EmptyState(
                        icon: Icons.rss_feed,
                        message: enabledCategories.isEmpty
                            ? l10n.rssNoCategoriesEnabled
                            : lastAggregation == null
                                ? l10n.rssNeverAggregated
                                : l10n.feedEmptyState,
                        color: context.categoryColors.rss.color,
                      ),
                    ],
                  );
                }
                return ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: items.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _RssHeader(lastAggregation: lastAggregation);
                    }
                    return RssItemTile(item: items[index - 1]);
                  },
                );
              },
              error: (error, stack) => _ErrorState(
                message: l10n.feedError(error.toString()),
                onRetry: _refresh,
              ),
              loading: () => const _FeedSkeletonList(),
            ),
          ),
        ),
      ],
    );
  }
}

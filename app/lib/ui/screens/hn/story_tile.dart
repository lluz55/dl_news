import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/feed_source_settings.dart';
import '../../../domain/hn/hn_providers.dart';
import '../../../domain/hn/story.dart';
import '../../../domain/hn/story_state_controller.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../domain/search/search_hit.dart';
import '../../widgets/rule_highlight.dart';
import '../../widgets/duplicate_badge.dart';
import '../collections/collections_ui.dart';
import '../../theme/app_category_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/open_link.dart';
import 'strip_html.dart';

class StoryTile extends ConsumerWidget {
  const StoryTile({
    super.key,
    required this.storyId,
    this.rank,
    this.viewMode = FeedViewMode.list,
  });

  final int storyId;

  /// Posição no ranking do feed (1-based). Quando fornecido, os 3 primeiros
  /// ganham destaque cromático próprio (ver [_RankBadge]).
  final int? rank;

  final FeedViewMode viewMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storyAsync = ref.watch(storyProvider(storyId));
    final l10n = AppLocalizations.of(context)!;

    return storyAsync.when(
      data: (story) =>
          _StoryTileContent(story: story, rank: rank, viewMode: viewMode),
      loading: () => const _FeedCardSkeleton(),
      error: (error, stack) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.postLoadError),
          ),
        ),
      ),
    );
  }
}

class _StoryTileContent extends ConsumerWidget {
  const _StoryTileContent({
    required this.story,
    this.rank,
    this.viewMode = FeedViewMode.list,
  });

  final Story story;
  final int? rank;
  final FeedViewMode viewMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final isCards = viewMode == FeedViewMode.cards;
    final snippet =
        isCards && story.text != null ? stripHtml(story.text!).trim() : '';
    final storyIdStr = story.id.toString();
    final isRead = ref.watch(readIdsProvider.select(
      (async) => async.asData?.value.contains(storyIdStr) ?? false,
    ));
    final isFavorite = ref.watch(favoriteIdsProvider.select(
      (async) => async.asData?.value.contains(storyIdStr) ?? false,
    ));

    final verdict = watchRuleVerdict(
      ref,
      SearchSource.hn,
      story.title,
      score: story.score,
    );
    if (verdict.muted) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final bgColor = isRead
        ? theme.colorScheme.surfaceContainerLow
        : theme.colorScheme.surfaceContainer;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: 4),
      child: Card(
        key: ValueKey(story.id),
        color: bgColor,
        shape: ruleHighlightShape(context, verdict.highlighted),
        child: InkWell(
          borderRadius: BorderRadius.circular(spacing.radiusLarge),
          onLongPress: () => showAddToCollectionSheet(
            context,
            source: SearchSource.hn,
            itemId: storyIdStr,
            title: story.title,
            url: story.url,
          ),
          onTap: () {
            ref.read(storyStateControllerProvider).markRead(storyIdStr);
            context.go('/stories/${story.id}');
          },
          child: Padding(
            padding: EdgeInsets.all(spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ScoreBadge(score: story.score, rank: rank),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        story.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isRead
                              ? theme.disabledColor
                              : theme.colorScheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (story.url != null)
                        TextButton(
                          onPressed: () => openLink(context, story.url!),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          child: Text(
                            story.url!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      if (snippet.isNotEmpty) ...[
                        SizedBox(height: spacing.xs),
                        Text(
                          snippet,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      SizedBox(height: spacing.sm),
                      _MetaRow(
                        author: story.by,
                        time: _relativeTime(story.time, l10n),
                        comments: story.descendants,
                      ),
                      DuplicateBadge(
                          source: SearchSource.hn, itemId: storyIdStr),
                    ],
                  ),
                ),
                SizedBox(width: spacing.xs),
                IconButton(
                  icon: Icon(
                    isFavorite ? Icons.star : Icons.star_border,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.postFavoriteTooltip,
                  onPressed: () => ref
                      .read(storyStateControllerProvider)
                      .setFavorite(storyIdStr, favorite: !isFavorite),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Badge de score da HN: pílula na cor da fonte (laranja, via
/// `context.categoryColors.hn`) com o score em destaque. Nos 3 primeiros
/// colocados do ranking, vira medalha (ouro/prata/bronze OKLCH) com o número
/// da posição — reforça a "campeonato" do feed sem poluir a lista.
class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.score, this.rank});

  final int score;
  final int? rank;

  static const _medals = {
    1: Color(0xFFF5B301),
    2: Color(0xFF9AA5B1),
    3: Color(0xFFC97B3D),
  };

  @override
  Widget build(BuildContext context) {
    final category = context.categoryColors.hn;
    final medal = rank != null && rank! <= 3 ? _medals[rank] : null;
    final bg = medal ?? category.soft;
    final fg = medal != null ? Colors.white : category.onSoft;

    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: medal != null
            ? Border.all(color: category.color.withAlpha(90), width: 1.5)
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.arrow_upward, size: 14, color: fg),
          const SizedBox(height: 2),
          Text(
            _formatScore(score),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (medal != null)
            Text(
              '#$rank',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: fg.withAlpha(200),
                  ),
            ),
        ],
      ),
    );
  }

  String _formatScore(int score) {
    if (score >= 1000) return '${(score / 1000).toStringAsFixed(1)}k';
    return score.toString();
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.author,
    required this.time,
    required this.comments,
  });

  final String author;
  final String time;
  final int comments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final tiny = theme.textTheme.labelSmall?.copyWith(color: muted);

    return DefaultTextStyle(
      style: tiny ?? const TextStyle(),
      child: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.person_outline, size: 12, color: muted),
          Text(author),
          const Text('·'),
          Icon(Icons.schedule, size: 12, color: muted),
          Text(time),
          const Text('·'),
          Icon(Icons.chat_bubble_outline, size: 12, color: muted),
          Text('$comments'),
        ],
      ),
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
                    SizedBox(height: spacing.sm),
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

String _relativeTime(DateTime time, AppLocalizations l10n) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return l10n.timeJustNow;
  if (diff.inHours < 1) return l10n.timeMinutesAgo(diff.inMinutes);
  if (diff.inDays < 1) return l10n.timeHoursAgo(diff.inHours);
  return l10n.timeDaysAgo(diff.inDays);
}

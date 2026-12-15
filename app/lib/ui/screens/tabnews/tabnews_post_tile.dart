import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/feed_source_settings.dart';
import '../../../domain/hn/hn_providers.dart';
import '../../../domain/hn/story_state_controller.dart';
import '../../../domain/tabnews/post.dart';
import '../../../domain/tts/sentences.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../domain/search/search_hit.dart';
import '../../widgets/rule_highlight.dart';
import '../../widgets/duplicate_badge.dart';
import '../collections/collections_ui.dart';
import '../../theme/app_category_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/open_link.dart';

class TabNewsPostTile extends ConsumerWidget {
  const TabNewsPostTile({
    super.key,
    required this.post,
    this.viewMode = FeedViewMode.list,
  });

  final TabNewsPost post;
  final FeedViewMode viewMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final isCards = viewMode == FeedViewMode.cards;
    final snippet =
        isCards && post.body != null ? stripMarkdown(post.body!).trim() : '';
    final storyIdStr = 'tn:${post.ownerUsername}/${post.slug}';
    final isRead = ref.watch(readIdsProvider.select(
      (async) => async.asData?.value.contains(storyIdStr) ?? false,
    ));
    final isFavorite = ref.watch(favoriteIdsProvider.select(
      (async) => async.asData?.value.contains(storyIdStr) ?? false,
    ));

    final verdict = watchRuleVerdict(
      ref,
      SearchSource.tabnews,
      post.title,
      score: post.tabcoins,
    );

    final theme = Theme.of(context);
    final bgColor = isRead
        ? theme.colorScheme.surfaceContainerLow
        : theme.colorScheme.surfaceContainer;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: 4),
      child: Card(
        key: ValueKey(post.id),
        color: bgColor,
        shape: ruleHighlightShape(context, verdict.highlighted),
        child: InkWell(
          borderRadius: BorderRadius.circular(spacing.radiusLarge),
          onLongPress: () => showAddToCollectionSheet(
            context,
            source: SearchSource.tabnews,
            itemId: '${post.ownerUsername}/${post.slug}',
            title: post.title,
            url: post.sourceUrl,
          ),
          onTap: () {
            ref.read(storyStateControllerProvider).markRead(storyIdStr);
            context.go('/stories/tabnews/${post.ownerUsername}/${post.slug}');
          },
          child: Padding(
            padding: EdgeInsets.all(spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TabNewsScoreBadge(tabcoins: post.tabcoins),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isRead
                              ? theme.disabledColor
                              : theme.colorScheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (post.sourceUrl != null)
                        TextButton(
                          onPressed: () => openLink(context, post.sourceUrl!),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          child: Text(
                            post.sourceUrl!,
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
                      _TabNewsMetaRow(
                        author: post.ownerUsername,
                        time: _relativeTime(post.publishedAt, l10n),
                        comments: post.childrenDeepCount,
                      ),
                      DuplicateBadge(
                        source: SearchSource.tabnews,
                        itemId: '${post.ownerUsername}/${post.slug}',
                      ),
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

/// Badge de tabcoins do TabNews: pílula na cor da fonte (verde, via
/// `context.categoryColors.tabnews`) — distingue a aba vizinha da HN à
/// primeira vista.
class _TabNewsScoreBadge extends StatelessWidget {
  const _TabNewsScoreBadge({required this.tabcoins});

  final int tabcoins;

  @override
  Widget build(BuildContext context) {
    final category = context.categoryColors.tabnews;
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: category.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: category.color.withAlpha(70), width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.monetization_on_outlined,
              size: 14, color: category.onSoft),
          const SizedBox(height: 2),
          Text(
            _formatScore(tabcoins),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: category.onSoft,
              fontFeatures: const [FontFeature.tabularFigures()],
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

class _TabNewsMetaRow extends StatelessWidget {
  const _TabNewsMetaRow({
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

String _relativeTime(DateTime time, AppLocalizations l10n) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return l10n.timeJustNow;
  if (diff.inHours < 1) return l10n.timeMinutesAgo(diff.inMinutes);
  if (diff.inDays < 1) return l10n.timeHoursAgo(diff.inHours);
  return l10n.timeDaysAgo(diff.inDays);
}

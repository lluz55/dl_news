import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../domain/hn/hn_providers.dart';
import '../../../domain/hn/story.dart';
import '../../../domain/hn/story_state_controller.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

class StoryTile extends ConsumerWidget {
  const StoryTile({super.key, required this.storyId});

  final int storyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storyAsync = ref.watch(storyProvider(storyId));
    final l10n = AppLocalizations.of(context)!;

    return storyAsync.when(
      data: (story) => _StoryTileContent(story: story),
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
  const _StoryTileContent({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final storyIdStr = story.id.toString();
    final isRead = ref.watch(readIdsProvider.select(
      (async) => async.asData?.value.contains(storyIdStr) ?? false,
    ));
    final isFavorite = ref.watch(favoriteIdsProvider.select(
      (async) => async.asData?.value.contains(storyIdStr) ?? false,
    ));

    final theme = Theme.of(context);
    final bgColor = isRead
        ? theme.colorScheme.surfaceContainerLow
        : theme.colorScheme.surfaceContainer;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: 4),
      child: Card(
        key: ValueKey(story.id),
        color: bgColor,
        child: InkWell(
          borderRadius: BorderRadius.circular(spacing.radiusLarge),
          onTap: () {
            ref.read(storyStateControllerProvider).markRead(storyIdStr);
            context.go('/stories/${story.id}');
          },
          child: Padding(
            padding: EdgeInsets.all(spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ScoreBadge(score: story.score),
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
                          onPressed: () => launchUrl(
                            Uri.parse(story.url!),
                            mode: LaunchMode.externalApplication,
                          ),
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
                      SizedBox(height: spacing.sm),
                      _MetaRow(
                        author: story.by,
                        time: _relativeTime(story.time, l10n),
                        comments: story.descendants,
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

class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(Icons.arrow_upward,
              size: 14, color: theme.colorScheme.onPrimaryContainer),
          Text(
            _formatScore(score),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onPrimaryContainer,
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

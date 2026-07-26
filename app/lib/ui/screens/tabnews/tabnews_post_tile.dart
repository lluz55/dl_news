import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../domain/hn/hn_providers.dart';
import '../../../domain/hn/story_state_controller.dart';
import '../../../domain/tabnews/post.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';

class TabNewsPostTile extends ConsumerWidget {
  const TabNewsPostTile({super.key, required this.post});

  final TabNewsPost post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final storyIdStr = 'tn:${post.ownerUsername}/${post.slug}';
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
        key: ValueKey(post.id),
        color: bgColor,
        child: InkWell(
          borderRadius: BorderRadius.circular(spacing.radiusLarge),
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
                          onPressed: () => launchUrl(
                            Uri.parse(post.sourceUrl!),
                            mode: LaunchMode.externalApplication,
                          ),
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
                      SizedBox(height: spacing.sm),
                      _TabNewsMetaRow(
                        author: post.ownerUsername,
                        time: _relativeTime(post.publishedAt, l10n),
                        comments: post.childrenDeepCount,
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

class _TabNewsScoreBadge extends StatelessWidget {
  const _TabNewsScoreBadge({required this.tabcoins});

  final int tabcoins;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(Icons.monetization_on_outlined,
              size: 14, color: theme.colorScheme.onTertiaryContainer),
          Text(
            _formatScore(tabcoins),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onTertiaryContainer,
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

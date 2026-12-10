import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/hn/comment.dart';
import '../../domain/hn/hn_providers.dart';
import '../../domain/hn/story.dart';
import '../../domain/hn/story_state_controller.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../ui/theme/app_category_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../widgets/safe_markdown_body.dart';
import 'hn/strip_html.dart';

class StoryDetailScreen extends ConsumerStatefulWidget {
  const StoryDetailScreen({super.key, required this.storyId});

  final int storyId;

  @override
  ConsumerState<StoryDetailScreen> createState() => _StoryDetailScreenState();
}

class _StoryDetailScreenState extends ConsumerState<StoryDetailScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(storyStateControllerProvider).markRead(widget.storyId.toString());
  }

  @override
  Widget build(BuildContext context) {
    final storyAsync = ref.watch(storyProvider(widget.storyId));
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.postDetailTitle)),
      body: storyAsync.when(
        data: (story) => _StoryDetailBody(story: story),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off_rounded,
                    size: 64,
                    color: Theme.of(context).colorScheme.error.withAlpha(150)),
                const SizedBox(height: 16),
                Text(l10n.postLoadError),
              ],
            ),
          ),
        ),
        loading: () => const _DetailSkeleton(),
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return ListView(
      padding: EdgeInsets.all(spacing.md),
      children: [
        const _SkelBox(height: 24, width: double.infinity),
        SizedBox(height: spacing.sm),
        const _SkelBox(height: 14, width: 200),
        SizedBox(height: spacing.lg),
        const _SkelBox(height: 14, width: double.infinity),
        SizedBox(height: spacing.xs),
        const _SkelBox(height: 14, width: double.infinity),
        SizedBox(height: spacing.xs),
        const _SkelBox(height: 14, width: 160),
        SizedBox(height: spacing.xl),
        const _SkelBox(height: 18, width: 120),
        SizedBox(height: spacing.md),
        ...List.generate(
            4,
            (_) => Padding(
                  padding: EdgeInsets.only(bottom: spacing.md),
                  child: const _SkelBox(height: 60, width: double.infinity),
                )),
      ],
    );
  }
}

class _SkelBox extends StatelessWidget {
  const _SkelBox({required this.height, required this.width});

  final double height;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}

class _StoryDetailBody extends ConsumerWidget {
  const _StoryDetailBody({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final kids = story.kids;
    final hasComments = kids.isNotEmpty;

    // `ListView.builder` em vez de `SingleChildScrollView`+`Column`: só as
    // threads-raiz visíveis são construídas, então só elas disparam o
    // `commentProvider` (1 request HTTP por comentário na API do HN) — um
    // post com centenas de comentários não faz mais um build ansioso da
    // árvore inteira nem uma tempestade de requests ao abrir. Índice 0 é o
    // cabeçalho (título/meta/texto); os demais são os comentários de topo
    // (cada `_CommentTile` ainda expande a própria subárvore ao ser
    // construído, mas isso agora acontece por thread visível, não tudo de
    // uma vez).
    return ListView.builder(
      padding: EdgeInsets.all(spacing.md),
      itemCount: 1 + (hasComments ? kids.length : 1),
      itemBuilder: (context, index) {
        if (index == 0) return _StoryHeader(story: story);
        if (!hasComments) {
          return _SectionEmpty(
              icon: Icons.forum_outlined, message: l10n.commentsEmptyState);
        }
        return _CommentTile(commentId: kids[index - 1], depth: 0);
      },
    );
  }
}

class _StoryHeader extends StatelessWidget {
  const _StoryHeader({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(story.title, style: theme.textTheme.headlineSmall),
        Padding(
          padding: EdgeInsets.only(top: spacing.sm),
          child: _MetaBar(
            score: story.score,
            author: story.by,
            time: _relativeTime(story.time, l10n),
            comments: story.descendants,
            url: story.url,
            urlHost: story.urlHost,
          ),
        ),
        if (story.text != null)
          Padding(
            padding: EdgeInsets.only(top: spacing.md),
            child: SafeMarkdownBody(
              data: stripHtml(story.text!),
              selectable: true,
              onTapLink: (text, href, title) {
                if (href != null) {
                  launchUrl(
                    Uri.parse(href),
                    mode: LaunchMode.externalApplication,
                  );
                }
              },
            ),
          ),
        Divider(height: spacing.xl + spacing.md),
        Text(
          l10n.commentsSectionTitle,
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        SizedBox(height: spacing.md),
      ],
    );
  }
}

class _MetaBar extends StatelessWidget {
  const _MetaBar({
    required this.score,
    required this.author,
    required this.time,
    required this.comments,
    this.url,
    this.urlHost,
  });

  final int score;
  final String author;
  final String time;
  final int comments;
  final String? url;
  final String? urlHost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hn = context.categoryColors.hn;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Chip(
                icon: Icons.arrow_upward,
                label: '$score',
                color: hn.soft,
                foreground: hn.onSoft),
            _Chip(
                icon: Icons.person_outline,
                label: author,
                color: theme.colorScheme.secondaryContainer),
            _Chip(
                icon: Icons.schedule,
                label: time,
                color: theme.colorScheme.tertiaryContainer),
            _Chip(
                icon: Icons.chat_bubble_outline,
                label: '$comments',
                color: theme.colorScheme.surfaceContainerHighest),
          ],
        ),
        if (url != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse(url!),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(urlHost ?? url!),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              textStyle: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.color,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = foreground ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionEmpty extends StatelessWidget {
  const _SectionEmpty({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(icon,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withAlpha(80)),
          const SizedBox(height: 8),
          Text(message,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Comentário aninhado com barra de profundidade colorida na margem
/// esquerda e suporte a collapse.
class _CommentTile extends ConsumerStatefulWidget {
  const _CommentTile({required this.commentId, required this.depth});

  final int commentId;
  final int depth;

  @override
  ConsumerState<_CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends ConsumerState<_CommentTile> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final commentAsync = ref.watch(commentProvider(widget.commentId));
    final l10n = AppLocalizations.of(context)!;

    return commentAsync.when(
      data: (comment) {
        if (comment.deleted || comment.text == null) {
          return _DeletedComment(depth: widget.depth, l10n: l10n);
        }
        return _CommentBody(
          comment: comment,
          depth: widget.depth,
          collapsed: _collapsed,
          onToggleCollapse: () => setState(() => _collapsed = !_collapsed),
        );
      },
      loading: () => _CommentSkeleton(depth: widget.depth),
      error: (error, stack) => Padding(
        padding: EdgeInsets.only(left: widget.depth * 16.0, top: 8),
        child: Text(l10n.postLoadError,
            style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}

class _DeletedComment extends StatelessWidget {
  const _DeletedComment({required this.depth, required this.l10n});

  final int depth;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(left: depth * 16.0, top: 8),
      child: Row(
        children: [
          Container(
              width: 3, height: 16, color: theme.disabledColor.withAlpha(60)),
          const SizedBox(width: 12),
          Text(
            l10n.commentDeletedPlaceholder,
            style: TextStyle(
              fontStyle: FontStyle.italic,
              fontSize: 12,
              color: theme.disabledColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentSkeleton extends StatelessWidget {
  const _CommentSkeleton({required this.depth});

  final int depth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(left: depth * 16.0, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 48,
            color: theme.colorScheme.surfaceContainerHighest,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 12,
                  width: 100,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 10,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 10,
                  width: 140,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentBody extends StatelessWidget {
  const _CommentBody({
    required this.comment,
    required this.depth,
    required this.collapsed,
    required this.onToggleCollapse,
  });

  final Comment comment;
  final int depth;
  final bool collapsed;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final depthColors = context.categoryColors.depthColors;
    final color = depthColors[depth % depthColors.length];

    return Padding(
      padding: EdgeInsets.only(left: depth * 16.0, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onToggleCollapse,
            child: Container(
              width: 3,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(180),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: onToggleCollapse,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Text(
                          comment.by ?? '',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _relativeTime(
                              comment.time, AppLocalizations.of(context)!),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          collapsed ? Icons.expand_more : Icons.expand_less,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                if (!collapsed) ...[
                  const SizedBox(height: 4),
                  SafeMarkdownBody(
                    data: stripHtml(comment.text!),
                    selectable: true,
                    onTapLink: (text, href, title) {
                      if (href != null) {
                        launchUrl(
                          Uri.parse(href),
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                  ),
                  if (comment.kids.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${comment.kids.length} respostas',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${comment.text!.length ~/ 80} linhas · ${comment.kids.length} respostas',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (!collapsed)
                  for (final kidId in comment.kids)
                    _CommentTile(commentId: kidId, depth: depth + 1),
              ],
            ),
          ),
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

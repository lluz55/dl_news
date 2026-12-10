import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/providers.dart';
import '../../../domain/hn/hn_providers.dart';
import '../../../domain/hn/story_state_controller.dart';
import '../../../domain/reader_settings.dart';
import '../../../domain/tabnews/comment.dart';
import '../../../domain/tabnews/post.dart';
import '../../../domain/tabnews/tabnews_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_category_colors.dart';
import '../../widgets/safe_markdown_body.dart';
import 'tabnews_comment_tile.dart';

class TabNewsPostDetailScreen extends ConsumerStatefulWidget {
  const TabNewsPostDetailScreen({
    super.key,
    required this.username,
    required this.slug,
  });

  final String username;
  final String slug;

  @override
  ConsumerState<TabNewsPostDetailScreen> createState() =>
      _TabNewsPostDetailScreenState();
}

class _TabNewsPostDetailScreenState
    extends ConsumerState<TabNewsPostDetailScreen> {
  @override
  void initState() {
    super.initState();
    ref
        .read(storyStateControllerProvider)
        .markRead('tn:${widget.username}/${widget.slug}');
  }

  @override
  Widget build(BuildContext context) {
    final postAsync = ref.watch(
      tabnewsPostProvider(
        (username: widget.username, slug: widget.slug),
      ),
    );
    final l10n = AppLocalizations.of(context)!;
    final storyIdStr = 'tn:${widget.username}/${widget.slug}';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.postDetailTitle),
        actions: [
          _FavoriteButton(storyId: storyIdStr),
          const _DecreaseFontSizeButton(),
          const _IncreaseFontSizeButton(),
          const _MonoFontButton(),
          const SizedBox(width: 8),
        ],
      ),
      body: postAsync.when(
        data: (post) => _PostDetailBody(post: post),
        error: (error, stack) => Center(child: Text(l10n.postLoadError)),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _FavoriteButton extends ConsumerWidget {
  const _FavoriteButton({required this.storyId});

  final String storyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isFavorite = ref.watch(favoriteIdsProvider.select(
      (async) => async.asData?.value.contains(storyId) ?? false,
    ));

    return IconButton(
      icon: Icon(isFavorite ? Icons.star : Icons.star_border),
      tooltip: l10n.postFavoriteTooltip,
      onPressed: () => ref
          .read(storyStateControllerProvider)
          .setFavorite(storyId, favorite: !isFavorite),
    );
  }
}

class _DecreaseFontSizeButton extends ConsumerWidget {
  const _DecreaseFontSizeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(readerSettingsProvider).valueOrNull ??
        ReaderSettings.defaults;
    final canDecrease = settings.fontSize > ReaderSettings.minFontSize;

    return IconButton(
      icon: const Icon(Icons.remove),
      tooltip: l10n.readerDecreaseFontSize,
      onPressed: canDecrease
          ? () {
              final repo = ref.read(readerSettingsRepositoryProvider);
              repo.setFontSize(settings.fontSize - ReaderSettings.fontSizeStep);
            }
          : null,
    );
  }
}

class _IncreaseFontSizeButton extends ConsumerWidget {
  const _IncreaseFontSizeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(readerSettingsProvider).valueOrNull ??
        ReaderSettings.defaults;
    final canIncrease = settings.fontSize < ReaderSettings.maxFontSize;

    return IconButton(
      icon: const Icon(Icons.add),
      tooltip: l10n.readerIncreaseFontSize,
      onPressed: canIncrease
          ? () {
              final repo = ref.read(readerSettingsRepositoryProvider);
              repo.setFontSize(settings.fontSize + ReaderSettings.fontSizeStep);
            }
          : null,
    );
  }
}

class _MonoFontButton extends ConsumerWidget {
  const _MonoFontButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(readerSettingsProvider).valueOrNull ??
        ReaderSettings.defaults;

    return IconButton(
      icon: Icon(
        Icons.font_download,
        color:
            settings.useMonoFont ? Theme.of(context).colorScheme.primary : null,
      ),
      tooltip: l10n.readerMonoFontTooltip,
      onPressed: () {
        final repo = ref.read(readerSettingsRepositoryProvider);
        repo.setUseMonoFont(!settings.useMonoFont);
      },
    );
  }
}

class _PostDetailBody extends ConsumerWidget {
  const _PostDetailBody({required this.post});

  final TabNewsPost post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final commentsAsync = ref.watch(tabnewsCommentsProvider((
      username: post.ownerUsername,
      slug: post.slug,
    )));

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(child: _PostHeader(post: post)),
        ),
        ...commentsAsync.when(
          data: (comments) {
            final flat = _flattenComments(comments);
            if (flat.isEmpty) {
              return [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(l10n.commentsEmptyState),
                  ),
                ),
              ];
            }
            return [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: flat.length,
                  itemBuilder: (context, i) {
                    final (comment, depth) = flat[i];
                    return TabNewsCommentTile(comment: comment, depth: depth);
                  },
                ),
              ),
            ];
          },
          loading: () => const [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                child: LinearProgressIndicator(),
              ),
            ),
          ],
          error: (error, stack) => [
            SliverToBoxAdapter(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                child: Text(l10n.postLoadError),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Achata a árvore de comentários (DFS, mantendo a profundidade para a
/// indentação) numa lista plana consumível por `SliverList.builder`.
List<(TabNewsComment, int)> _flattenComments(List<TabNewsComment> roots) {
  final flat = <(TabNewsComment, int)>[];
  void walk(List<TabNewsComment> list, int depth) {
    for (final comment in list) {
      flat.add((comment, depth));
      if (comment.children.isNotEmpty) walk(comment.children, depth + 1);
    }
  }

  walk(roots, 0);
  return flat;
}

class _PostHeader extends ConsumerWidget {
  const _PostHeader({required this.post});

  final TabNewsPost post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final url = post.sourceUrl;
    final settings = ref.watch(readerSettingsProvider).valueOrNull ??
        ReaderSettings.defaults;
    final fontFamily = settings.useMonoFont ? 'monospace' : null;

    final tabnewsColor = context.categoryColors.tabnews;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          post.title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontSize: settings.fontSize + 4,
                fontFamily: fontFamily,
              ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: tabnewsColor.soft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: tabnewsColor.color.withAlpha(80)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.monetization_on_outlined,
                      size: 13, color: tabnewsColor.onSoft),
                  const SizedBox(width: 4),
                  Text(
                    '${post.tabcoins}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tabnewsColor.onSoft,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ),
            Text(
              l10n.postSubtitle(
                post.tabcoins,
                post.ownerUsername,
                _absoluteTime(post.publishedAt),
                post.childrenDeepCount,
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        if (url != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () =>
                launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new),
            label: Text(post.urlHost ?? url),
          ),
        ],
        if (post.body != null) ...[
          const SizedBox(height: 12),
          DefaultTextStyle(
            style: TextStyle(
              fontSize: settings.fontSize,
              fontFamily: fontFamily,
            ),
            child: SafeMarkdownBody(
              data: post.body!,
              selectable: true,
              onTapLink: (text, href, title) {
                if (href != null) {
                  launchUrl(
                    Uri.parse(href),
                    mode: LaunchMode.externalApplication,
                  );
                }
              },
              styleSheet: MarkdownStyleSheet(
                p: TextStyle(
                  fontSize: settings.fontSize,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ),
        ],
        const Divider(height: 32),
        Text(
          l10n.commentsSectionTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

String _absoluteTime(DateTime time) =>
    '${time.day.toString().padLeft(2, '0')}/${time.month.toString().padLeft(2, '0')}/${time.year}';

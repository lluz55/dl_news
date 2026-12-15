import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/feed_source_settings.dart';
import '../../../domain/llm/llm_providers.dart';
import '../../../domain/rss/rss_providers.dart';
import '../../../domain/rss/rss_sort.dart';

import '../../../domain/rss/rss_category.dart';
import '../../../domain/rss/rss_item.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../domain/search/search_hit.dart';
import '../../widgets/rule_highlight.dart';
import '../../widgets/duplicate_badge.dart';
import '../../widgets/remote_image.dart';
import '../collections/collections_ui.dart';
import '../../theme/app_category_colors.dart';
import '../../theme/app_spacing.dart';

String rssCategoryLabel(RssCategory category, AppLocalizations l10n) =>
    switch (category) {
      RssCategory.petrolina => l10n.rssCategoryPetrolina,
      RssCategory.juazeiro => l10n.rssCategoryJuazeiro,
      RssCategory.tecnologia => l10n.rssCategoryTecnologia,
      RssCategory.inteligenciaArtificial =>
        l10n.rssCategoryInteligenciaArtificial,
      RssCategory.brasil => l10n.rssCategoryBrasil,
    };

IconData rssCategoryIcon(RssCategory category) => switch (category) {
      RssCategory.petrolina || RssCategory.juazeiro => Icons.place_outlined,
      RssCategory.tecnologia => Icons.computer_outlined,
      RssCategory.inteligenciaArtificial => Icons.psychology_outlined,
      RssCategory.brasil => Icons.public_outlined,
    };

/// Nota (0–100) mostrada quando a ordenação é "Relevantes"/"Para você".
class _RssScoreBadge extends ConsumerWidget {
  const _RssScoreBadge({required this.item});

  final RssItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(rssSortProvider);
    if (sort == RssSort.recent) return const SizedBox.shrink();
    final score = rssItemScore(
      item,
      sort,
      llmScores: ref.watch(llmRssScoresProvider).valueOrNull ?? const {},
      model: ref.watch(rankModelProvider).valueOrNull,
    );
    if (score == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(right: context.spacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, size: 12, color: theme.colorScheme.tertiary),
          const SizedBox(width: 2),
          Text(
            '$score',
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.tertiary),
          ),
        ],
      ),
    );
  }
}

/// Cartão de item RSS: fonte/categoria, título, resumo e idade. Tap abre a
/// matéria no leitor do app; o marcador salva para ler depois.
class RssItemTile extends ConsumerWidget {
  const RssItemTile({
    super.key,
    required this.item,
    this.viewMode = FeedViewMode.list,
  });

  final RssItem item;
  final FeedViewMode viewMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final isCards = viewMode == FeedViewMode.cards;
    final excerpt = isCards ? _rssCardExcerpt(item) : null;
    final verdict = watchRuleVerdict(ref, SearchSource.rss, item.title);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: 4),
      child: Card(
        key: ValueKey(item.id),
        shape: ruleHighlightShape(context, verdict.highlighted),
        child: InkWell(
          borderRadius: BorderRadius.circular(spacing.radiusLarge),
          onTap: () => context.go(rssArticleLocation(item.id)),
          onLongPress: () => showAddToCollectionSheet(
            context,
            source: SearchSource.rss,
            itemId: item.id,
            title: item.title,
            url: item.link,
          ),
          child: Padding(
            padding: EdgeInsets.all(spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _CategoryChip(category: item.category),
                    Text(
                      ' · ',
                      style: theme.textTheme.labelSmall,
                    ),
                    Expanded(
                      child: Text(
                        item.sourceName,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (item.isPodcast || item.isYoutube)
                      Padding(
                        padding: EdgeInsets.only(right: spacing.xs),
                        child: Icon(
                          item.isPodcast
                              ? Icons.podcasts
                              : Icons.smart_display_outlined,
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    _RssScoreBadge(item: item),
                    DuplicateBadge(source: SearchSource.rss, itemId: item.id),
                    if (!isCards && item.publishedAt != null) ...[
                      SizedBox(width: spacing.sm),
                      Text(
                        _relativeTime(item.publishedAt!, l10n),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (!isCards) _RssSaveButton(item: item),
                  ],
                ),
                SizedBox(height: spacing.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                            maxLines: isCards ? 2 : null,
                            overflow: isCards ? TextOverflow.ellipsis : null,
                          ),
                          if (isCards) ...[
                            if (excerpt != null) ...[
                              SizedBox(height: spacing.xs),
                              _RssExcerpt(text: excerpt, maxLines: 3),
                            ],
                          ] else if (item.summary != null) ...[
                            SizedBox(height: spacing.xs),
                            _RssExcerpt(text: item.summary!, maxLines: 2),
                          ],
                        ],
                      ),
                    ),
                    if (item.imageUrl != null)
                      RemoteImage(
                        item.imageUrl!,
                        width: isCards ? 112 : 96,
                        height: isCards ? 84 : 72,
                        padding: EdgeInsets.only(left: spacing.sm),
                      ),
                  ],
                ),
                if (isCards) ...[
                  SizedBox(height: spacing.xs),
                  Row(
                    children: [
                      if (item.publishedAt != null)
                        Text(
                          rssRelativeTime(item.publishedAt!, l10n),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const Spacer(),
                      _RssSaveButton(item: item),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _rssCardExcerpt(RssItem item) {
  final summary = item.summary?.trim();
  if (summary != null && summary.isNotEmpty) return summary;
  final content = item.content;
  if (content == null) return null;
  final normalized = content.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.isEmpty) return null;
  if (normalized.length <= 500) return normalized;
  return '${normalized.substring(0, 500).trimRight()}…';
}

class _RssExcerpt extends StatelessWidget {
  const _RssExcerpt({required this.text, required this.maxLines});

  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _RssSaveButton extends ConsumerWidget {
  const _RssSaveButton({required this.item});

  final RssItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: item.saved ? l10n.rssRemoveSaved : l10n.rssSaveForLater,
      icon: Icon(
        item.saved ? Icons.bookmark : Icons.bookmark_outline,
        size: 20,
      ),
      onPressed: () => toggleRssSaved(ref, item),
    );
  }
}

/// Chip de categoria RSS na cor da categoria (via
/// `context.categoryColors`) — fundo suave + ícone/texto saturados. É o
/// principal marcador visual da aba RSS: cada categoria tem cor própria.
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category});

  final RssCategory category;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.categoryColors.rssCategory(category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.color.withAlpha(60)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(rssCategoryIcon(category), size: 12, color: colors.onSoft),
          const SizedBox(width: 4),
          Text(
            rssCategoryLabel(category, l10n),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSoft,
                  fontWeight: FontWeight.w600,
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

/// Rota do leitor de uma matéria RSS (id = link, codificado na query).
String rssArticleLocation(String id) =>
    '/stories/rss?id=${Uri.encodeQueryComponent(id)}';

String rssRelativeTime(DateTime time, AppLocalizations l10n) =>
    _relativeTime(time, l10n);

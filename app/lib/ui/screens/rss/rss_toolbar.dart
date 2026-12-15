import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/llm/llm_providers.dart';
import '../../../domain/rss/rss_category.dart';
import '../../../domain/rss/rss_item.dart';
import '../../../domain/rss/rss_providers.dart';
import '../../../domain/rss/rss_settings.dart';
import '../../../domain/rss/rss_sort.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../../theme/components/app_bottom_sheet.dart';
import '../../theme/components/app_text_field.dart';
import '../../widgets/explain_dialog.dart';
import 'rss_item_tile.dart';

String _sortLabel(RssSort s, AppLocalizations l10n) => switch (s) {
      RssSort.recent => l10n.sortRecent,
      RssSort.relevant => l10n.sortRelevant,
      RssSort.forYou => l10n.sortForYou,
    };

/// Linha discreta acima da lista: última atualização, filtro de temas (vários
/// de uma vez) e ordenação. Avisa quando a ordenação escolhida não muda nada.
class RssToolbar extends ConsumerWidget {
  const RssToolbar({
    super.key,
    required this.lastAggregation,
    required this.items,
  });

  final DateTime? lastAggregation;
  final List<RssItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final sort = ref.watch(rssSortProvider);
    final filter = ref.watch(rssFilterProvider);
    final llm = ref.watch(llmRssScoresProvider).valueOrNull ?? const {};
    final model = ref.watch(rankModelProvider).valueOrNull;
    final noScores = sort != RssSort.recent &&
        items.isNotEmpty &&
        items.every(
            (i) => rssItemScore(i, sort, llmScores: llm, model: model) == null);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  lastAggregation == null
                      ? l10n.rssNeverAggregated
                      : l10n.rssLastAggregation(
                          rssRelativeTime(lastAggregation!, l10n),
                        ),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ),
              TextButton.icon(
                onPressed: () => showAppBottomSheet<void>(
                  context: context,
                  builder: (_) => const RssFilterSheet(),
                ),
                icon: Badge(
                  isLabelVisible: filter.isNotEmpty,
                  label: Text('${filter.length}'),
                  child: const Icon(Icons.tune, size: 18),
                ),
                label: Text(l10n.rssFilter),
              ),
              PopupMenuButton<RssSort>(
                tooltip: l10n.rssSortTooltip,
                initialValue: sort,
                onSelected: (s) => ref.read(rssSortProvider.notifier).state = s,
                itemBuilder: (_) => [
                  for (final s in RssSort.values)
                    PopupMenuItem(value: s, child: Text(_sortLabel(s, l10n))),
                ],
                child: Padding(
                  padding: EdgeInsets.all(spacing.sm),
                  child: Row(
                    children: [
                      Text(_sortLabel(sort, l10n),
                          style: theme.textTheme.labelLarge),
                      const Icon(Icons.arrow_drop_down, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (noScores)
            Row(
              children: [
                Expanded(
                  child: Text(l10n.rssSortNoScores,
                      style: theme.textTheme.labelSmall),
                ),
                TextButton(
                  onPressed: () => showExplainDialog(
                    context,
                    title: _sortLabel(sort, l10n),
                    message: sort == RssSort.relevant
                        ? l10n.rssSortWhyRelevant
                        : l10n.rssSortWhyForYou,
                    technical: 'LLM scores: ${llm.length}\n'
                        'local model: +${model?.positives ?? 0} / '
                        '-${model?.negatives ?? 0} (min 3/3)',
                  ),
                  child: Text(l10n.explainWhy),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Filtro (vários temas) e prioridade ("ver primeiro").
class RssFilterSheet extends ConsumerStatefulWidget {
  const RssFilterSheet({super.key});

  @override
  ConsumerState<RssFilterSheet> createState() => _RssFilterSheetState();
}

class _RssFilterSheetState extends ConsumerState<RssFilterSheet> {
  final _keywords = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _keywords.dispose();
    super.dispose();
  }

  Future<void> _save(RssSettings settings) =>
      ref.read(rssSettingsRepositoryProvider).saveExtras(settings);

  void _saveKeywords(RssSettings s) => _save(s.copyWith(priorityKeywords: [
        for (final k in _keywords.text.split(','))
          if (k.trim().isNotEmpty) k.trim(),
      ]));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final async = ref.watch(rssSettingsProvider);
    final settings = async.valueOrNull ?? RssSettings.defaults;
    if (!_loaded && async.hasValue) {
      _loaded = true;
      _keywords.text = settings.priorityKeywords.join(', ');
    }
    final filter = ref.watch(rssFilterProvider);
    final priority = settings.priorityCategories;
    final enabled = settings.enabledCategories;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.md,
        spacing.md,
        spacing.md,
        spacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l10n.rssFilterShow,
                      style: theme.textTheme.titleSmall),
                ),
                if (filter.isNotEmpty)
                  TextButton(
                    onPressed: () => ref
                        .read(rssFilterProvider.notifier)
                        .state = const <RssCategory>{},
                    child: Text(l10n.rssFilterAll),
                  ),
              ],
            ),
            Wrap(
              spacing: spacing.sm,
              runSpacing: spacing.xs,
              children: [
                for (final c in enabled)
                  FilterChip(
                    label: Text(rssCategoryLabel(c, l10n)),
                    selected: filter.contains(c),
                    onSelected: (on) => ref
                        .read(rssFilterProvider.notifier)
                        .update((f) => on ? {...f, c} : f.difference({c})),
                  ),
              ],
            ),
            SizedBox(height: spacing.lg),
            Text(l10n.rssPriorityTitle, style: theme.textTheme.titleSmall),
            Text(l10n.rssPriorityHelp, style: theme.textTheme.bodySmall),
            SizedBox(height: spacing.sm),
            Wrap(
              spacing: spacing.sm,
              runSpacing: spacing.xs,
              children: [
                for (final c in enabled)
                  FilterChip(
                    showCheckmark: false,
                    avatar: priority.contains(c)
                        ? CircleAvatar(
                            child: Text('${priority.indexOf(c) + 1}',
                                style: theme.textTheme.labelSmall),
                          )
                        : null,
                    label: Text(rssCategoryLabel(c, l10n)),
                    selected: priority.contains(c),
                    onSelected: (on) => _save(settings.copyWith(
                      priorityCategories: on
                          ? [...priority, c]
                          : [
                              for (final p in priority)
                                if (p != c) p,
                            ],
                    )),
                  ),
              ],
            ),
            SizedBox(height: spacing.md),
            AppTextField(
              controller: _keywords,
              label: l10n.rssPriorityKeywords,
              hint: l10n.rssPriorityKeywordsHint,
              textInputAction: TextInputAction.done,
              onChanged: (_) => _saveKeywords(settings),
            ),
          ],
        ),
      ),
    );
  }
}

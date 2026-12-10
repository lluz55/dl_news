import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/dedupe/dedupe_providers.dart';
import '../../domain/search/search_hit.dart';
import '../../l10n/gen/app_localizations.dart';
import '../screens/search/search_screen.dart'
    show searchSourceIcon, searchSourceLabel;
import '../theme/app_spacing.dart';

/// "+N": a mesma notícia aparece em outras fontes (índice local). Toque abre
/// a lista; some quando não há duplicatas.
class DuplicateBadge extends ConsumerWidget {
  const DuplicateBadge({super.key, required this.source, required this.itemId});

  final SearchSource source;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final related = ref
            .watch(relatedItemsProvider((source: source, id: itemId)))
            .valueOrNull ??
        const [];
    if (related.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Tooltip(
      message: l10n.dedupeTooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(context.spacing.radius),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  title: Text(
                    l10n.dedupeSheetTitle(related.length + 1),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                for (final r in related)
                  ListTile(
                    leading: Icon(searchSourceIcon(r.source)),
                    title: Text(r.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(searchSourceLabel(r.source, l10n)),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      context.go(SearchHit(
                        source: r.source,
                        itemId: r.id,
                        title: r.title,
                        snippet: '',
                      ).location);
                    },
                  ),
              ],
            ),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: context.spacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.layers_outlined,
                  size: 14, color: theme.colorScheme.primary),
              const SizedBox(width: 2),
              Text(
                l10n.dedupeAlsoIn(related.length),
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

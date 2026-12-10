import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/collections/collection.dart';
import '../../../domain/collections/collections_providers.dart';
import '../../../domain/search/search_hit.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../search/search_screen.dart' show searchSourceIcon, searchSourceLabel;

/// Folha "Adicionar à coleção" para um item (RSS, HN, TabNews).
Future<void> showAddToCollectionSheet(
  BuildContext context, {
  required SearchSource source,
  required String itemId,
  required String title,
  String? url,
}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _AddToCollectionSheet(
        source: source,
        itemId: itemId,
        title: title,
        url: url,
      ),
    );

class _AddToCollectionSheet extends ConsumerStatefulWidget {
  const _AddToCollectionSheet({
    required this.source,
    required this.itemId,
    required this.title,
    this.url,
  });

  final SearchSource source;
  final String itemId;
  final String title;
  final String? url;

  @override
  ConsumerState<_AddToCollectionSheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<_AddToCollectionSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  CollectionItem _item(String collectionId) => CollectionItem(
        collectionId: collectionId,
        source: widget.source,
        itemId: widget.itemId,
        title: widget.title,
        url: widget.url,
      );

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final repo = ref.read(collectionsRepositoryProvider);
    final id = const Uuid().v4();
    await repo.create(id, name);
    await repo.add(_item(id));
    _name.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final collections = ref.watch(collectionsProvider).valueOrNull ?? const [];
    final member = ref
            .watch(collectionMembershipProvider(
                (source: widget.source, id: widget.itemId)))
            .valueOrNull ??
        const <String>{};
    final repo = ref.read(collectionsRepositoryProvider);
    final tags = ref
            .watch(itemTagsProvider((source: widget.source, id: widget.itemId)))
            .valueOrNull ??
        const <String>[];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.symmetric(horizontal: spacing.md),
          children: [
            Text(l10n.collectionsAddTo,
                style: Theme.of(context).textTheme.titleMedium),
            if (tags.isNotEmpty) ...[
              SizedBox(height: spacing.sm),
              Wrap(
                spacing: spacing.xs,
                children: [for (final t in tags) Chip(label: Text('#$t'))],
              ),
            ],
            for (final c in collections)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.name),
                value: member.contains(c.id),
                onChanged: (v) => v == true
                    ? repo.add(_item(c.id))
                    : repo.remove(_item(c.id)),
              ),
            SizedBox(height: spacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration:
                        InputDecoration(labelText: l10n.collectionsNewName),
                    onSubmitted: (_) => _create(),
                  ),
                ),
                IconButton(
                  tooltip: l10n.collectionsCreate,
                  icon: const Icon(Icons.add),
                  onPressed: _create,
                ),
              ],
            ),
            SizedBox(height: spacing.md),
          ],
        ),
      ),
    );
  }
}

/// Coleções (manuais, sincronizadas) e tags automáticas (locais).
class CollectionsScreen extends ConsumerWidget {
  const CollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final collections = ref.watch(collectionsProvider).valueOrNull ?? const [];
    final tags = ref.watch(topTagsProvider).valueOrNull ?? const [];
    final repo = ref.read(collectionsRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.collectionsTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              if (collections.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: spacing.lg),
                  child:
                      Text(l10n.collectionsEmpty, textAlign: TextAlign.center),
                ),
              for (final c in collections)
                ExpansionTile(
                  key: ValueKey(c.id),
                  title: Text(c.name),
                  trailing: IconButton(
                    tooltip: l10n.collectionsDelete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => repo.deleteCollection(c.id),
                  ),
                  children: [_CollectionItems(collectionId: c.id)],
                ),
              if (tags.isNotEmpty) ...[
                SizedBox(height: spacing.lg),
                Text(l10n.collectionsAutoTags,
                    style: Theme.of(context).textTheme.titleMedium),
                SizedBox(height: spacing.sm),
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  children: [
                    for (final t in tags)
                      ActionChip(
                        label: Text('#${t.tag} (${t.count})'),
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          builder: (_) => _TagResults(tag: t.tag),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CollectionItems extends ConsumerWidget {
  const _CollectionItems({required this.collectionId});

  final String collectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final items =
        ref.watch(collectionItemsProvider(collectionId)).valueOrNull ??
            const [];
    if (items.isEmpty) return ListTile(title: Text(l10n.collectionsNoItems));
    return Column(
      children: [
        for (final i in items)
          ListTile(
            leading: Icon(searchSourceIcon(i.source)),
            title: Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(searchSourceLabel(i.source, l10n)),
            onTap: () => context.go(i.location),
            trailing: IconButton(
              tooltip: l10n.collectionsRemoveItem,
              icon: const Icon(Icons.close),
              onPressed: () =>
                  ref.read(collectionsRepositoryProvider).remove(i),
            ),
          ),
      ],
    );
  }
}

class _TagResults extends ConsumerWidget {
  const _TagResults({required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final items = ref.watch(tagItemsProvider(tag)).valueOrNull ?? const [];
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title:
                Text('#$tag', style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final i in items)
            ListTile(
              leading: Icon(searchSourceIcon(i.source)),
              title:
                  Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(searchSourceLabel(i.source, l10n)),
              onTap: () {
                Navigator.of(context).pop();
                context.go(SearchHit(
                  source: i.source,
                  itemId: i.itemId,
                  title: i.title,
                  snippet: '',
                ).location);
              },
            ),
        ],
      ),
    );
  }
}

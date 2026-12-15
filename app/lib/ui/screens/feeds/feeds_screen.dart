import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/opml/opml.dart';
import '../../../domain/opml/opml_service.dart';
import '../../../domain/rss/rss_category.dart';
import '../../../domain/rss/rss_providers.dart';
import '../../../domain/rss/rss_settings.dart';
import '../../../domain/rss/user_feed.dart';
import '../../../domain/rss/user_feed_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../../theme/components/app_text_field.dart';
import '../rss/rss_item_tile.dart' show rssCategoryLabel;

String feedKindLabel(FeedKind k, AppLocalizations l10n) => switch (k) {
      FeedKind.rss => l10n.feedKindRss,
      FeedKind.reddit => 'Reddit',
      FeedKind.lobsters => 'Lobsters',
      FeedKind.lemmy => 'Lemmy',
      FeedKind.mastodon => 'Mastodon',
      FeedKind.youtube => 'YouTube',
      FeedKind.podcast => l10n.feedKindPodcast,
    };

IconData feedKindIcon(FeedKind k) => switch (k) {
      FeedKind.rss => Icons.rss_feed,
      FeedKind.reddit => Icons.forum_outlined,
      FeedKind.lobsters => Icons.hub_outlined,
      FeedKind.lemmy => Icons.groups_outlined,
      FeedKind.mastodon => Icons.alternate_email,
      FeedKind.youtube => Icons.smart_display_outlined,
      FeedKind.podcast => Icons.podcasts,
    };

/// Hint do campo de entrada por tipo de feed.
String feedKindHint(FeedKind k, AppLocalizations l10n) => switch (k) {
      FeedKind.rss => 'https://exemplo.com/feed.xml',
      FeedKind.reddit => 'r/rust',
      FeedKind.lobsters => l10n.feedHintLobsters,
      FeedKind.lemmy => '!linux@lemmy.ml',
      FeedKind.mastodon => '@user@mastodon.social  /  #flutter@fosstodon.org',
      FeedKind.youtube => '@canal  /  https://www.youtube.com/channel/UC…',
      FeedKind.podcast => 'https://exemplo.com/podcast.xml',
    };

FeedSpec? feedSpecFor(FeedKind k, String input) => switch (k) {
      FeedKind.rss => FeedPresets.custom(input),
      FeedKind.reddit => FeedPresets.reddit(input),
      FeedKind.lobsters => FeedPresets.lobsters(input),
      FeedKind.lemmy => FeedPresets.lemmy(input),
      FeedKind.mastodon => FeedPresets.mastodon(input),
      FeedKind.youtube => FeedPresets.youtube(input),
      FeedKind.podcast => FeedPresets.podcast(input),
    };

/// Gerência dos feeds do usuário: presets (Reddit, Lobsters, Lemmy,
/// Mastodon, YouTube, podcasts), URL livre e importação/exportação OPML.
class FeedsScreen extends ConsumerWidget {
  const FeedsScreen({super.key});

  Future<RssCategory?> _pickCategory(BuildContext context, WidgetRef ref) {
    final enabled =
        ref.read(rssSettingsProvider).valueOrNull?.enabledCategories ??
            RssSettings.defaults.enabledCategories;
    final l10n = AppLocalizations.of(context)!;
    return showDialog<RssCategory>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.feedsPickCategory),
        children: [
          for (final c in enabled.isEmpty ? RssCategory.values : enabled)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(c),
              child: Text(rssCategoryLabel(c, l10n)),
            ),
        ],
      ),
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'OPML', extensions: ['opml', 'xml']),
    ]);
    if (file == null || !context.mounted) return;
    final category = await _pickCategory(context, ref);
    if (category == null) return;
    try {
      final feeds = userFeedsFromOpml(await file.readAsString(), category);
      final added = await ref.read(userFeedsRepositoryProvider).addNew(feeds);
      messenger.showSnackBar(
        SnackBar(
            content: Text(l10n.feedsImported(added, feeds.length - added))),
      );
    } on OpmlFormatException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.feedsImportInvalid)));
    }
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final xml = opmlForExport(
      userFeeds: ref.read(userFeedsProvider).valueOrNull ?? const [],
      settings:
          ref.read(rssSettingsProvider).valueOrNull ?? RssSettings.defaults,
      folderName: (c) => rssCategoryLabel(c, l10n),
    );
    try {
      final loc = await getSaveLocation(
        suggestedName: 'dl_news.opml',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'OPML', extensions: ['opml']),
        ],
      );
      if (loc == null) return;
      await XFile.fromData(
        utf8.encode(xml),
        mimeType: 'text/x-opml',
        name: 'dl_news.opml',
      ).saveTo(loc.path);
      messenger.showSnackBar(SnackBar(content: Text(l10n.feedsExported)));
    } on UnimplementedError {
      // Plataformas sem diálogo de salvar (Web): copia o OPML.
      await Clipboard.setData(ClipboardData(text: xml));
      messenger.showSnackBar(SnackBar(content: Text(l10n.feedsExportCopied)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final feeds = ref.watch(userFeedsProvider).valueOrNull ?? const [];
    final repo = ref.read(userFeedsRepositoryProvider);
    final settings =
        ref.watch(rssSettingsProvider).valueOrNull ?? RssSettings.defaults;
    Future<void> save(RssSettings s) =>
        ref.read(rssSettingsRepositoryProvider).saveExtras(s);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsFeedsTitle),
        actions: [
          PopupMenuButton<String>(
            tooltip: l10n.feedsOpmlMenu,
            onSelected: (v) =>
                v == 'import' ? _import(context, ref) : _export(context, ref),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'import', child: Text(l10n.feedsImportOpml)),
              PopupMenuItem(value: 'export', child: Text(l10n.feedsExportOpml)),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(l10n.feedsAdd),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => AddFeedDialog(
            fetchPage: ref.read(rssApiClientProvider).fetch,
            categories:
                ref.read(rssSettingsProvider).valueOrNull?.enabledCategories ??
                    RssSettings.defaults.enabledCategories,
            onSave: (spec, category) => repo.upsert(UserFeed(
              id: const Uuid().v4(),
              url: spec.url,
              title: spec.title,
              kind: spec.kind,
              category: category,
            )),
          ),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.only(bottom: spacing.xl * 3),
            children: [
              _SectionTitle(l10n.feedsMineTitle),
              if (feeds.isEmpty)
                Padding(
                  padding: EdgeInsets.all(spacing.md),
                  child: Text(l10n.feedsEmpty),
                ),
              for (final f in feeds)
                ListTile(
                  key: ValueKey(f.id),
                  leading: Icon(feedKindIcon(f.kind)),
                  title: Text(f.title, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${feedKindLabel(f.kind, l10n)} · '
                    '${rssCategoryLabel(f.category, l10n)}',
                  ),
                  trailing: _FeedActions(
                    enabled: f.enabled,
                    onChanged: (v) => repo.setEnabled(f.id, v),
                    onDelete: () => repo.delete(f.id),
                  ),
                ),
              _SectionTitle(l10n.feedsDefaultTitle),
              for (final f in rssFeeds)
                if (!settings.removedFeeds.contains(f.url))
                  ListTile(
                    key: ValueKey(f.url),
                    leading: Icon(feedKindIcon(FeedPresets.detectKind(f.url))),
                    title: Text(f.sourceName, overflow: TextOverflow.ellipsis),
                    subtitle: Text(rssCategoryLabel(f.category, l10n)),
                    trailing: _FeedActions(
                      enabled: !settings.disabledFeeds.contains(f.url),
                      onChanged: (v) => save(settings.copyWith(
                        disabledFeeds: v
                            ? settings.disabledFeeds.difference({f.url})
                            : {...settings.disabledFeeds, f.url},
                      )),
                      onDelete: () => save(settings.copyWith(
                        removedFeeds: {...settings.removedFeeds, f.url},
                      )),
                    ),
                  ),
              if (settings.removedFeeds.isNotEmpty)
                TextButton.icon(
                  onPressed: () =>
                      save(settings.copyWith(removedFeeds: const {})),
                  icon: const Icon(Icons.restore),
                  label: Text(
                      l10n.feedsRestoreDefaults(settings.removedFeeds.length)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.fromLTRB(spacing.md, spacing.md, spacing.md, 0),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }
}

class _FeedActions extends StatelessWidget {
  const _FeedActions({
    required this.enabled,
    required this.onChanged,
    required this.onDelete,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(value: enabled, onChanged: onChanged),
          IconButton(
            tooltip: AppLocalizations.of(context)!.feedsDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: onDelete,
          ),
        ],
      );
}

class AddFeedDialog extends StatefulWidget {
  const AddFeedDialog({
    super.key,
    required this.categories,
    required this.onSave,
    this.fetchPage,
  });

  final List<RssCategory> categories;
  final Future<void> Function(FeedSpec spec, RssCategory category) onSave;

  /// Para descobrir o `channel_id` de um `@canal` do YouTube.
  final Future<String> Function(String url)? fetchPage;

  @override
  State<AddFeedDialog> createState() => _AddFeedDialogState();
}

class _AddFeedDialogState extends State<AddFeedDialog> {
  final _input = TextEditingController();
  FeedKind _kind = FeedKind.rss;
  late RssCategory _category = widget.categories.isEmpty
      ? RssCategory.tecnologia
      : widget.categories.first;
  bool _invalid = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    var spec = feedSpecFor(_kind, _input.text);
    final page = FeedPresets.youtubeChannelPage(_input.text);
    if (spec == null && _kind == FeedKind.youtube && page != null) {
      try {
        final html = await widget.fetchPage?.call(page);
        final id = FeedPresets.youtubeChannelId(html ?? '');
        if (id != null) {
          final name = Uri.parse(page).pathSegments.last;
          spec = FeedSpec(FeedPresets.youtube(id)!.url, '$name (YouTube)',
              FeedKind.youtube);
        }
      } catch (_) {
        // Sem rede ou bloqueado (CORS na Web): cai na mensagem de inválido.
      }
      if (!mounted) return;
    }
    if (spec == null) {
      setState(() => _invalid = true);
      return;
    }
    await widget.onSave(spec, _category);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final cats =
        widget.categories.isEmpty ? RssCategory.values : widget.categories;
    return AlertDialog(
      title: Text(l10n.feedsAdd),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<FeedKind>(
                initialValue: _kind,
                decoration: InputDecoration(labelText: l10n.feedsType),
                items: [
                  for (final k in FeedKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Row(children: [
                        Icon(feedKindIcon(k), size: 18),
                        SizedBox(width: spacing.sm),
                        Text(feedKindLabel(k, l10n)),
                      ]),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _kind = v ?? _kind;
                  _invalid = false;
                }),
              ),
              SizedBox(height: spacing.md),
              AppTextField(
                controller: _input,
                autofocus: true,
                hint: feedKindHint(_kind, l10n),
                errorText: _invalid ? l10n.feedsInvalidInput : null,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _invalid = false),
                onSubmitted: (_) => _save(),
              ),
              SizedBox(height: spacing.md),
              DropdownButtonFormField<RssCategory>(
                initialValue: _category,
                decoration: InputDecoration(labelText: l10n.feedsCategory),
                items: [
                  for (final c in cats)
                    DropdownMenuItem(
                      value: c,
                      child: Text(rssCategoryLabel(c, l10n)),
                    ),
                ],
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.rulesSave)),
      ],
    );
  }
}

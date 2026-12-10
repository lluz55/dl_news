import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/providers.dart';
import '../../../domain/llm/llm_providers.dart';
import '../../../domain/offline/offline_providers.dart';
import '../../../domain/reader_settings.dart';
import '../../../domain/rss/rss_item.dart';
import '../../../domain/tts/tts_providers.dart';
import '../../../domain/rss/rss_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../domain/search/search_hit.dart';
import '../../widgets/read_tracking_scope.dart';
import '../../widgets/podcast_player.dart';
import '../../widgets/tts_mini_player.dart';
import '../../widgets/safe_markdown_body.dart';
import '../collections/collections_ui.dart';
import '../../theme/app_spacing.dart';
import 'rss_item_tile.dart';

/// Leitor de matéria RSS no app: título, fonte, texto extraído (com as
/// preferências de leitura) e ações de salvar/abrir no navegador. Quando a
/// extração não é possível, mostra o resumo do feed.
class RssArticleScreen extends ConsumerWidget {
  const RssArticleScreen({super.key, required this.articleId});

  final String articleId;

  /// Largura máxima de leitura confortável em telas largas.
  static const _maxReadingWidth = 720.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final itemAsync = ref.watch(rssItemProvider(articleId));
    final item = itemAsync.valueOrNull;

    return Scaffold(
      bottomNavigationBar: const TtsMiniPlayer(),
      appBar: AppBar(
        actions: [
          if (item != null) ...[
            IconButton(
              tooltip: item.saved ? l10n.rssRemoveSaved : l10n.rssSaveForLater,
              icon: Icon(item.saved ? Icons.bookmark : Icons.bookmark_outline),
              onPressed: () => toggleRssSaved(ref, item),
            ),
            IconButton(
              tooltip: l10n.ttsListen,
              icon: const Icon(Icons.headphones_outlined),
              onPressed: () => ref.read(ttsControllerProvider.notifier).play(
                    title: item.title,
                    text: [
                      item.title,
                      ref
                              .read(rssArticleContentProvider(item.id))
                              .valueOrNull ??
                          item.content ??
                          item.summary ??
                          '',
                    ].join('\n\n'),
                  ),
            ),
            IconButton(
              tooltip: l10n.collectionsAddTo,
              icon: const Icon(Icons.collections_bookmark_outlined),
              onPressed: () => showAddToCollectionSheet(
                context,
                source: SearchSource.rss,
                itemId: item.id,
                title: item.title,
                url: item.link,
              ),
            ),
            IconButton(
              tooltip: l10n.rssOpenInBrowser,
              icon: const Icon(Icons.open_in_browser),
              onPressed: () => _openExternal(item.link),
            ),
          ],
        ],
      ),
      body: itemAsync.when(
        data: (item) => item == null
            ? Center(child: Text(l10n.rssArticleNotFound))
            : _ArticleBody(item: item),
        error: (e, _) => Center(child: Text(l10n.feedError(e.toString()))),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

Future<void> _openExternal(String link) => launchUrl(
      Uri.parse(link),
      mode: LaunchMode.externalApplication,
    );

class _ArticleBody extends ConsumerWidget {
  const _ArticleBody({required this.item});

  final RssItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final reader = ref.watch(readerSettingsProvider).valueOrNull ??
        ReaderSettings.defaults;
    final bodyStyle = theme.textTheme.bodyLarge?.copyWith(
      fontSize: reader.fontSize,
      height: 1.6,
      fontFamily: reader.useMonoFont ? 'monospace' : null,
    );
    final contentAsync = ref.watch(rssArticleContentProvider(item.id));

    Widget content = contentAsync.when(
      data: (text) => text == null
          ? _Fallback(item: item, style: bodyStyle)
          : SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final p in text.split('\n\n'))
                    Padding(
                      padding: EdgeInsets.only(bottom: spacing.md),
                      child: Text(p, style: bodyStyle),
                    ),
                ],
              ),
            ),
      error: (_, __) => _Fallback(item: item, style: bodyStyle),
      loading: () => Padding(
        padding: EdgeInsets.symmetric(vertical: spacing.xl),
        child: Row(
          children: [
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: spacing.md),
            Text(l10n.rssArticleLoading),
          ],
        ),
      ),
    );

    return ReadTrackingScope(
      source: SearchSource.rss,
      itemId: item.id,
      label: item.sourceName,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: RssArticleScreen._maxReadingWidth),
          child: ListView(
            padding: EdgeInsets.all(spacing.lg),
            children: [
              Text(
                [
                  item.sourceName,
                  if (item.publishedAt != null)
                    rssRelativeTime(item.publishedAt!, l10n),
                ].join(' · '),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: spacing.sm),
              SelectableText(item.title, style: theme.textTheme.headlineSmall),
              SizedBox(height: spacing.lg),
              if (item.isPodcast) ...[
                PodcastPlayer(
                  url: item.mediaUrl!,
                  knownDuration: item.durationSeconds == null
                      ? null
                      : Duration(seconds: item.durationSeconds!),
                ),
                SizedBox(height: spacing.md),
              ],
              _OfflineImages(articleId: item.id),
              _AiSummaryCard(item: item, contentAsync: contentAsync),
              content,
            ],
          ),
        ),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.item, required this.style});

  final RssItem item;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: EdgeInsets.all(spacing.md),
            child: Text(
              l10n.rssArticleUnavailable,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
        if (item.summary != null) ...[
          SizedBox(height: spacing.md),
          SelectableText(item.summary!, style: style),
        ],
        SizedBox(height: spacing.lg),
        FilledButton.icon(
          onPressed: () => _openExternal(item.link),
          icon: const Icon(Icons.open_in_browser),
          label: Text(
            item.isYoutube ? l10n.rssWatchOnYoutube : l10n.rssOpenInBrowser,
          ),
        ),
      ],
    );
  }
}

/// Imagens da matéria em cache offline (arquivos locais; ver OfflineCache).
class _OfflineImages extends ConsumerWidget {
  const _OfflineImages({required this.articleId});

  final String articleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paths =
        ref.watch(offlineImagesProvider(articleId)).valueOrNull ?? const [];
    if (paths.isEmpty) return const SizedBox.shrink();
    final spacing = context.spacing;
    return Padding(
      padding: EdgeInsets.only(bottom: spacing.md),
      child: Column(
        children: [
          for (final p in paths.take(3))
            Padding(
              padding: EdgeInsets.only(bottom: spacing.sm),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(spacing.radius),
                child: Image.file(
                  File(p),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Resumir com IA" (opt-in): envia o texto extraído ao endpoint configurado
/// e guarda o resumo localmente. Só aparece com a IA habilitada.
class _AiSummaryCard extends ConsumerStatefulWidget {
  const _AiSummaryCard({required this.item, required this.contentAsync});

  final RssItem item;
  final AsyncValue<String?> contentAsync;

  @override
  ConsumerState<_AiSummaryCard> createState() => _AiSummaryCardState();
}

class _AiSummaryCardState extends ConsumerState<_AiSummaryCard> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _summarize() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final text = widget.contentAsync.valueOrNull ??
          widget.item.summary ??
          widget.item.title;
      await ref.read(llmServiceProvider).summarizeArticle(
            source: SearchSource.rss,
            itemId: widget.item.id,
            title: widget.item.title,
            text: text,
          );
      ref.invalidate(llmItemNoteProvider);
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(llmSettingsProvider).valueOrNull;
    if (settings == null ||
        !settings.enabled ||
        !settings.privacyAcknowledged) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final note = ref
        .watch(
            llmItemNoteProvider((source: SearchSource.rss, id: widget.item.id)))
        .valueOrNull;
    final summary = note?.summary;
    return Padding(
      padding: EdgeInsets.only(bottom: spacing.md),
      child: summary != null
          ? Card(
              child: Padding(
                padding: EdgeInsets.all(spacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.aiSummaryTitle,
                        style: Theme.of(context).textTheme.labelLarge),
                    SizedBox(height: spacing.sm),
                    SafeMarkdownBody(data: summary, selectable: true),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _summarize,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_outlined),
                  label: Text(_busy ? l10n.aiSummarizing : l10n.aiSummarize),
                ),
                if (_failed)
                  Padding(
                    padding: EdgeInsets.only(top: spacing.xs),
                    child: Text(l10n.aiSummaryError),
                  ),
              ],
            ),
    );
  }
}

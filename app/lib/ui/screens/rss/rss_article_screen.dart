import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../widgets/explain_dialog.dart';
import '../../widgets/open_link.dart';
import '../../widgets/remote_image.dart';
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
                              .valueOrNull
                              ?.text ??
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
              onPressed: () => openLink(context, item.link),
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
      data: (result) => result.text == null
          ? _Fallback(item: item, style: bodyStyle, result: result)
          : SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final p in result.text!.split('\n\n'))
                    Padding(
                      padding: EdgeInsets.only(bottom: spacing.md),
                      child: Text(p, style: bodyStyle),
                    ),
                ],
              ),
            ),
      error: (e, _) => _Fallback(
        item: item,
        style: bodyStyle,
        result: ArticleContent.failed(ArticleFailure.network, '$e'),
      ),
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
  const _Fallback({
    required this.item,
    required this.style,
    required this.result,
  });

  final RssItem item;
  final TextStyle? style;
  final ArticleContent result;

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.rssArticleUnavailable,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                SizedBox(height: spacing.sm),
                Text(
                  switch (result.failure) {
                    ArticleFailure.youtube => l10n.articleWhyYoutube,
                    ArticleFailure.googleNews => l10n.articleWhyGoogleNews,
                    ArticleFailure.http => l10n.articleWhyHttp,
                    ArticleFailure.network =>
                      kIsWeb ? l10n.articleWhyCors : l10n.articleWhyNetwork,
                    ArticleFailure.noText || null => l10n.articleWhyNoText,
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                TechnicalDetails([
                  'URL: ${item.link}',
                  'reason: ${result.failure?.name}',
                  if (result.detail != null) result.detail!,
                ].join('\n')),
              ],
            ),
          ),
        ),
        if (item.summary != null) ...[
          SizedBox(height: spacing.md),
          SelectableText(item.summary!, style: style),
        ],
        SizedBox(height: spacing.lg),
        FilledButton.icon(
          onPressed: () => openLink(context, item.link),
          icon: const Icon(Icons.open_in_browser),
          label: Text(
            item.isYoutube ? l10n.rssWatchOnYoutube : l10n.rssOpenArticle,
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
    if (paths.isEmpty) {
      final url = ref.watch(rssItemProvider(articleId)).valueOrNull?.imageUrl;
      if (url == null) return const SizedBox.shrink();
      return RemoteImage(
        url,
        width: double.infinity,
        height: 220,
        padding: EdgeInsets.only(bottom: context.spacing.md),
      );
    }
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
  final AsyncValue<ArticleContent> contentAsync;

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
      final text = widget.contentAsync.valueOrNull?.text ??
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

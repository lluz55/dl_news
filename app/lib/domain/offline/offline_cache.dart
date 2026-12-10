import 'dart:io';

import 'package:flutter/foundation.dart' show compute, kIsWeb;

import '../../data/local/offline_assets_repository.dart';
import '../../data/remote/article_extractor.dart';
import '../../data/remote/article_images.dart';
import '../rss/rss_item.dart';
import 'offline_settings.dart';

/// Decide se o pré-download automático pode usar a rede agora.
abstract class NetworkPolicy {
  /// `true` se há rede e, com [unmeteredOnly], ela não é medida (Wi-Fi/
  /// ethernet).
  Future<bool> canPrefetch({required bool unmeteredOnly});
}

/// Parâmetros e resultado de extração rodando em isolate.
class _Extracted {
  const _Extracted(this.text, this.images);

  final String? text;
  final List<String> images;
}

class _ExtractJob {
  const _ExtractJob(this.html, this.baseUrl);

  final String html;
  final String baseUrl;
}

_Extracted _extract(_ExtractJob job) => _Extracted(
      extractArticleText(job.html),
      extractArticleImages(job.html, baseUrl: job.baseUrl),
    );

/// Cache offline de matérias (roadmap #2): texto extraído (em
/// `rss_articles.content`) + imagens em disco, dentro de um orçamento.
/// Dependências injetadas para teste (sem rede/disco reais).
class OfflineCache {
  OfflineCache({
    required this.assets,
    required this.fetchHtml,
    required this.fetchBytes,
    required this.directory,
    required this.network,
    required this.settings,
    required this.setContent,
    required this.savedItems,
  });

  final OfflineAssetsRepository assets;
  final Future<String> Function(String url) fetchHtml;
  final Future<List<int>> Function(String url) fetchBytes;
  final Future<Directory> Function() directory;
  final NetworkPolicy network;
  final Future<OfflineSettings> Function() settings;
  final Future<void> Function(String id, String content) setContent;
  final Future<List<RssItem>> Function() savedItems;

  /// Teto por imagem (evita baixar arquivos gigantes).
  static const maxImageBytes = 5 * 1024 * 1024;

  Future<void>? _prefetching;

  /// Baixa texto (sempre — foi pedido pelo usuário) e imagens (se a rede
  /// permitir) de [item]. Falhas de rede são silenciosas: o item continua
  /// salvo e o prefetch tenta de novo depois.
  Future<void> cacheArticle(RssItem item) async {
    final cfg = await settings();
    final wantsImages = !kIsWeb &&
        (await assets.forArticle(item.id)).isEmpty &&
        await network.canPrefetch(unmeteredOnly: cfg.unmeteredOnly);
    if (item.content != null && !wantsImages) return;
    final String html;
    try {
      html = await fetchHtml(item.link);
    } catch (_) {
      return;
    }
    final result = await compute(_extract, _ExtractJob(html, item.link));
    if (item.content == null && result.text != null) {
      await setContent(item.id, result.text!);
    }
    if (wantsImages) {
      await _downloadImages(item.id, result.images);
      await enforceBudget(cfg.budgetBytes, protectedId: item.id);
    }
  }

  Future<void> _downloadImages(String articleId, List<String> urls) async {
    final dir = await directory();
    await dir.create(recursive: true);
    for (final url in urls) {
      try {
        final bytes = await fetchBytes(url);
        if (bytes.isEmpty || bytes.length > maxImageBytes) continue;
        final file = File(
          '${dir.path}/${articleId.hashCode.toUnsigned(32).toRadixString(16)}'
          '_${url.hashCode.toUnsigned(32).toRadixString(16)}.${_ext(url)}',
        );
        await file.writeAsBytes(bytes, flush: true);
        await assets.add(OfflineAsset(
          articleId: articleId,
          url: url,
          path: file.path,
          bytes: bytes.length,
          createdAt: DateTime.now(),
        ));
      } catch (_) {
        // Imagem individual falhou: segue com as demais.
      }
    }
  }

  static String _ext(String url) {
    final m =
        RegExp(r'\.(jpe?g|png|webp|gif|avif)(?:$|\?)', caseSensitive: false)
            .firstMatch(Uri.tryParse(url)?.path ?? url);
    return (m?.group(1) ?? 'img').toLowerCase();
  }

  /// Remove as imagens mais antigas até caber em [budgetBytes], poupando
  /// as de [protectedId] (a que acabou de ser baixada).
  Future<void> enforceBudget(int budgetBytes, {String? protectedId}) async {
    var total = await assets.totalBytes();
    if (total <= budgetBytes) return;
    for (final a
        in await assets.oldestFirst({if (protectedId != null) protectedId})) {
      if (total <= budgetBytes) break;
      try {
        final f = File(a.path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
      await assets.deleteByPath(a.path);
      total -= a.bytes;
    }
  }

  /// Completa o cache dos itens salvos (sem conteúdo ou sem imagens) quando
  /// a rede permite. Execuções concorrentes compartilham a mesma.
  Future<void> prefetchSaved() =>
      _prefetching ??= _prefetchSaved().whenComplete(() => _prefetching = null);

  Future<void> _prefetchSaved() async {
    final cfg = await settings();
    if (!await network.canPrefetch(unmeteredOnly: cfg.unmeteredOnly)) return;
    final cached = await assets.cachedArticleIds();
    for (final item in await savedItems()) {
      if (item.content != null && (kIsWeb || cached.contains(item.id))) {
        continue;
      }
      await cacheArticle(item);
    }
  }

  /// Apaga todas as imagens em cache (botão "limpar" nas configurações).
  Future<void> clearImages() async {
    for (final a in await assets.all()) {
      try {
        final f = File(a.path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await assets.clear();
  }
}

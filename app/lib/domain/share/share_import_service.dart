import 'package:flutter/foundation.dart' show compute;

import '../../data/local/rss_article_local_repository.dart';
import '../../data/remote/article_extractor.dart';
import 'shared_link.dart';

/// Importa um link recebido (Android: "Compartilhar"; demais plataformas:
/// colar URL) como item **salvo** ("ler depois"). Baixa a página para pegar
/// título e texto (leitura offline); falha de rede deixa o link salvo só com
/// a URL — o prefetch offline completa depois.
class ShareImportService {
  ShareImportService({required this.articles, required this.fetchHtml});

  final RssArticleLocalRepository articles;
  final Future<String> Function(String url) fetchHtml;

  /// Retorna o id (URL) salvo, ou `null` se [text] não tem URL.
  Future<String?> importText(String? text, {DateTime? now}) async {
    final url = extractSharedUrl(text);
    if (url == null) return null;
    await articles.upsertShared(url, now ?? DateTime.now());
    try {
      final html = await fetchHtml(url);
      final title = extractPageTitle(html);
      if (title != null) await articles.setTitle(url, title);
      final body = await compute(extractArticleText, html);
      if (body != null) await articles.setContent(url, body);
    } catch (_) {}
    return url;
  }
}

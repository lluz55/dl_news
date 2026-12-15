import 'rss_category.dart';

/// Um item (notícia) extraído de um feed RSS/Atom. Imutável; agregado nos horários
/// agendados e guardado em `rss_articles` (ver rss_schedule.dart).
class RssItem {
  const RssItem({
    required this.category,
    required this.sourceName,
    required this.title,
    required this.link,
    required this.publishedAt,
    this.summary,
    this.content,
    this.saved = false,
    this.mediaUrl,
    this.mediaType,
    this.durationSeconds,
    this.imageUrl,
  });

  final RssCategory category;
  final String sourceName;
  final String title;
  final String link;

  /// Data de publicação quando o feed fornece; null caso contrário (a UI
  /// ordena itens sem data por último).
  final DateTime? publishedAt;

  /// Resumo (description/summary) já sem HTML; pode ser null/vazio.
  final String? summary;

  /// Texto da matéria extraído para leitura no app (parágrafos separados
  /// por linha em branco); null = ainda não carregado/indisponível.
  final String? content;

  /// Marcado para ler depois — nunca podado pela agregação.
  final bool saved;

  /// Áudio do episódio (podcast: `<enclosure>`), quando o item tem mídia.
  final String? mediaUrl;
  final String? mediaType;
  final int? durationSeconds;

  /// Imagem de capa (do feed ou `og:image` da matéria).
  final String? imageUrl;

  bool get isPodcast =>
      mediaUrl != null && (mediaType ?? '').startsWith('audio');

  /// Vídeo do YouTube (feed `videos.xml`) — abre fora do app.
  bool get isYoutube =>
      Uri.tryParse(link)?.host.toLowerCase().endsWith('youtube.com') ?? false;

  /// Chave estável para `ValueKey`/seleção — link é único o suficiente na
  /// prática (feeds usam URL canônica por item).
  String get id => link;
}

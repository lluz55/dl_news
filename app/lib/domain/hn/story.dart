/// Uma story do Hacker News (conteúdo remoto puro — sem estado do usuário
/// como lido/favorito, que vive em [StoryStateRepository]).
///
/// Não depende de Flutter, HTTP ou SQLite — camada de domínio pura (ver
/// knowledge/concepts/architecture.md).
class Story {
  const Story({
    required this.id,
    required this.title,
    required this.by,
    required this.score,
    required this.descendants,
    required this.time,
    required this.kids,
    this.url,
    this.text,
  });

  final int id;
  final String title;

  /// `null` para posts "Ask HN"/texto puro — nesse caso [text] tem o corpo.
  final String? url;
  final String by;
  final int score;

  /// Número total de comentários (incluindo respostas aninhadas), como
  /// reportado pela API — não é o tamanho de [kids] (que só lista os
  /// comentários de primeiro nível).
  final int descendants;
  final DateTime time;

  /// Ids dos comentários de primeiro nível.
  final List<int> kids;

  /// Corpo em HTML de posts sem [url] (Ask HN, texto puro).
  final String? text;

  /// Domínio da URL externa, para exibir algo como "(nytimes.com)" — `null`
  /// quando não há [url] ou quando ela não pôde ser parseada.
  String? get urlHost {
    final url = this.url;
    if (url == null) return null;
    return Uri.tryParse(url)?.host.isEmpty ?? true ? null : Uri.parse(url).host;
  }

  /// Constrói a partir do JSON cru da API do Hacker News
  /// (`https://hacker-news.firebaseio.com/v0/item/{id}.json`).
  factory Story.fromJson(Map<String, dynamic> json) => Story(
        id: json['id'] as int,
        title: json['title'] as String? ?? '',
        url: json['url'] as String?,
        by: json['by'] as String? ?? '[deletado]',
        score: json['score'] as int? ?? 0,
        descendants: json['descendants'] as int? ?? 0,
        time: DateTime.fromMillisecondsSinceEpoch(
          (json['time'] as int? ?? 0) * 1000,
        ),
        kids: (json['kids'] as List<dynamic>?)?.cast<int>() ?? const [],
        text: json['text'] as String?,
      );
}

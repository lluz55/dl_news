/// Um comentário do Hacker News. Só o nível buscado é representado aqui —
/// [kids] lista ids de respostas que não são buscadas automaticamente
/// (evita expandir a árvore inteira, potencialmente enorme, de uma vez).
class Comment {
  const Comment({
    required this.id,
    required this.by,
    required this.text,
    required this.time,
    required this.kids,
    required this.deleted,
  });

  final int id;

  /// `null` quando o comentário foi removido/está "morto".
  final String? by;

  /// Corpo em HTML — `null` quando [deleted] é `true`.
  final String? text;
  final DateTime time;
  final List<int> kids;
  final bool deleted;

  factory Comment.fromJson(Map<String, dynamic> json) => Comment(
        id: json['id'] as int,
        by: json['by'] as String?,
        text: json['text'] as String?,
        time: DateTime.fromMillisecondsSinceEpoch(
          (json['time'] as int? ?? 0) * 1000,
        ),
        kids: (json['kids'] as List<dynamic>?)?.cast<int>() ?? const [],
        deleted: (json['deleted'] as bool?) == true ||
            (json['dead'] as bool?) == true,
      );

  /// Usado quando a API retorna `null` para o id (comentário apagado e
  /// removido do índice, não só marcado como deletado).
  factory Comment.removed(int id) => Comment(
        id: id,
        by: null,
        text: null,
        time: DateTime.fromMillisecondsSinceEpoch(0),
        kids: const [],
        deleted: true,
      );
}

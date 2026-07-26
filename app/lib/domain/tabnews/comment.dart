class TabNewsComment {
  const TabNewsComment({
    required this.id,
    required this.ownerUsername,
    required this.body,
    required this.publishedAt,
    required this.children,
    required this.tabcoins,
    this.deleted = false,
  });

  final String id;
  final String ownerUsername;
  final String? body;
  final DateTime publishedAt;
  final List<TabNewsComment> children;
  final int tabcoins;
  final bool deleted;

  factory TabNewsComment.fromJson(Map<String, dynamic> json) {
    final deleted = json['deleted_at'] != null;
    return TabNewsComment(
      id: json['id'] as String,
      ownerUsername: json['owner_username'] as String? ?? '',
      body: json['body'] as String?,
      publishedAt: DateTime.parse(
        (json['published_at'] as String?) ?? json['created_at'] as String,
      ),
      children: (json['children'] as List<dynamic>?)
              ?.map(
                (e) => TabNewsComment.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      tabcoins: json['tabcoins'] as int? ?? 0,
      deleted: deleted,
    );
  }
}

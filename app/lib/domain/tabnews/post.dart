class TabNewsPost {
  const TabNewsPost({
    required this.id,
    required this.slug,
    required this.title,
    required this.ownerUsername,
    required this.tabcoins,
    required this.childrenDeepCount,
    required this.publishedAt,
    this.sourceUrl,
    this.body,
  });

  final String id;
  final String slug;
  final String title;
  final String ownerUsername;
  final int tabcoins;
  final int childrenDeepCount;
  final String? sourceUrl;
  final String? body;
  final DateTime publishedAt;

  String? get urlHost {
    final url = sourceUrl;
    if (url == null) return null;
    return Uri.tryParse(url)?.host.isEmpty ?? true ? null : Uri.parse(url).host;
  }

  factory TabNewsPost.fromJson(Map<String, dynamic> json) => TabNewsPost(
        id: json['id'] as String,
        slug: json['slug'] as String,
        title: json['title'] as String? ?? '',
        ownerUsername: json['owner_username'] as String? ?? '[deletado]',
        tabcoins: json['tabcoins'] as int? ?? 0,
        childrenDeepCount: json['children_deep_count'] as int? ?? 0,
        publishedAt: DateTime.parse(
          (json['published_at'] as String?) ?? json['created_at'] as String,
        ),
        sourceUrl: json['source_url'] as String?,
        body: json['body'] as String?,
      );
}

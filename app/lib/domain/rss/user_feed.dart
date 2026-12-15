import 'rss_category.dart';

/// Tipo de fonte — define o ícone e o tratamento do item (podcast tem áudio,
/// YouTube abre o vídeo). Todos são lidos como RSS/Atom público.
enum FeedKind { rss, reddit, lobsters, lemmy, mastodon, youtube, podcast }

/// Feed adicionado pelo usuário (OPML, preset ou URL). Sincroniza entre
/// dispositivos (preferência do usuário) — tabela `user_feeds`.
class UserFeed {
  const UserFeed({
    required this.id,
    required this.url,
    required this.title,
    required this.kind,
    required this.category,
    this.enabled = true,
  });

  final String id;
  final String url;
  final String title;
  final FeedKind kind;
  final RssCategory category;
  final bool enabled;

  RssFeed toRssFeed() =>
      RssFeed(category: category, sourceName: title, url: url);

  UserFeed copyWith({bool? enabled}) => UserFeed(
        id: id,
        url: url,
        title: title,
        kind: kind,
        category: category,
        enabled: enabled ?? this.enabled,
      );
}

/// Resultado de um preset: URL do feed e título sugerido.
class FeedSpec {
  const FeedSpec(this.url, this.title, this.kind);

  final String url;
  final String title;
  final FeedKind kind;
}

/// Construtores de URL para as plataformas com RSS/Atom público
/// (roadmap #12/#14). Entradas são normalizadas; inválidas → `null`.
class FeedPresets {
  const FeedPresets._();

  static final _slug = RegExp(r'^[A-Za-z0-9_\-]+$');
  static final _host = RegExp(r'^[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)+$');

  /// `r/rust`, `/r/rust` ou `rust`.
  static FeedSpec? reddit(String input) {
    final name = input.trim().replaceFirst(RegExp(r'^/?r/'), '');
    if (!_slug.hasMatch(name)) return null;
    return FeedSpec(
        'https://www.reddit.com/r/$name/.rss', 'r/$name', FeedKind.reddit);
  }

  /// Vazio = página inicial; senão uma tag (`rust`).
  static FeedSpec? lobsters([String tag = '']) {
    final t = tag.trim();
    if (t.isEmpty) {
      return const FeedSpec(
          'https://lobste.rs/rss', 'Lobsters', FeedKind.lobsters);
    }
    if (!_slug.hasMatch(t)) return null;
    return FeedSpec(
        'https://lobste.rs/t/$t.rss', 'Lobsters · $t', FeedKind.lobsters);
  }

  /// `community@instance.tld` ou `!community@instance.tld`.
  static FeedSpec? lemmy(String input) {
    final m = RegExp(r'^!?([A-Za-z0-9_\-]+)@(.+)$').firstMatch(input.trim());
    if (m == null || !_host.hasMatch(m.group(2)!)) return null;
    final c = m.group(1)!, host = m.group(2)!;
    return FeedSpec(
        'https://$host/feeds/c/$c.xml', '!$c@$host', FeedKind.lemmy);
  }

  /// `@user@instance.tld` (perfil) ou `#tag@instance.tld` (hashtag).
  static FeedSpec? mastodon(String input) {
    final s = input.trim();
    final user = RegExp(r'^@?([A-Za-z0-9_]+)@(.+)$').firstMatch(s);
    final tag =
        RegExp(r'^#([\p{L}\p{N}_]+)@(.+)$', unicode: true).firstMatch(s);
    if (tag != null && _host.hasMatch(tag.group(2)!)) {
      return FeedSpec('https://${tag.group(2)}/tags/${tag.group(1)}.rss',
          '#${tag.group(1)}@${tag.group(2)}', FeedKind.mastodon);
    }
    if (user != null && _host.hasMatch(user.group(2)!)) {
      return FeedSpec('https://${user.group(2)}/@${user.group(1)}.rss',
          '@${user.group(1)}@${user.group(2)}', FeedKind.mastodon);
    }
    return null;
  }

  /// Id do canal (`UC…`) ou URL `youtube.com/channel/UC…`.
  static FeedSpec? youtube(String input) {
    final s = input.trim();
    final id = RegExp(r'(UC[A-Za-z0-9_\-]{22})').firstMatch(s)?.group(1);
    if (id == null) return null;
    return FeedSpec('https://www.youtube.com/feeds/videos.xml?channel_id=$id',
        'YouTube $id', FeedKind.youtube);
  }

  /// `@canal` ou URL de canal sem o id: página a consultar para achar o
  /// `channel_id` (ver [youtubeChannelId]). `null` se não parecer um canal.
  static String? youtubeChannelPage(String input) {
    final s = input.trim();
    if (RegExp(r'^@[\w.\-]+$').hasMatch(s)) return 'https://www.youtube.com/$s';
    final uri = Uri.tryParse(s.startsWith('http') ? s : 'https://$s');
    if (uri == null ||
        !const ['youtube.com', 'www.youtube.com', 'm.youtube.com']
            .contains(uri.host)) {
      return null;
    }
    return uri.pathSegments.isEmpty
        ? null
        : uri.replace(scheme: 'https').toString();
  }

  /// Extrai o id do canal do HTML da página do canal.
  static String? youtubeChannelId(String html) =>
      RegExp(r'channel_id=(UC[A-Za-z0-9_\-]{22})').firstMatch(html)?.group(1);

  /// URL direta do feed de podcast.
  static FeedSpec? podcast(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return FeedSpec(uri.toString(), uri.host, FeedKind.podcast);
  }

  /// Qualquer feed por URL; tenta reconhecer a plataforma.
  static FeedSpec? custom(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return FeedSpec(uri.toString(), uri.host, detectKind(uri.toString()));
  }

  static FeedKind detectKind(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.endsWith('reddit.com')) return FeedKind.reddit;
    if (host == 'lobste.rs') return FeedKind.lobsters;
    if (host.endsWith('youtube.com')) return FeedKind.youtube;
    if (url.contains('/feeds/c/')) return FeedKind.lemmy;
    if (RegExp(r'/@[^/]+\.rss$|/tags/[^/]+\.rss$').hasMatch(url)) {
      return FeedKind.mastodon;
    }
    return FeedKind.rss;
  }
}

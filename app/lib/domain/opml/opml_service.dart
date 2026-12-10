import 'package:uuid/uuid.dart';

import '../rss/rss_category.dart';
import '../rss/rss_settings.dart';
import '../rss/user_feed.dart';
import 'opml.dart';

/// Converte um OPML em feeds do usuário na [category] escolhida (as pastas
/// do OPML não mapeiam para as categorias fixas do app). URLs já presentes
/// no catálogo estático são ignoradas.
List<UserFeed> userFeedsFromOpml(
  String xml,
  RssCategory category, {
  String Function()? newId,
}) {
  final id = newId ?? () => const Uuid().v4();
  final catalog = {for (final f in rssFeeds) f.url};
  return [
    for (final f in parseOpml(xml))
      if (!catalog.contains(f.url))
        UserFeed(
          id: id(),
          url: f.url,
          title: f.title,
          kind: FeedPresets.detectKind(f.url),
          category: category,
        ),
  ];
}

/// OPML com o catálogo das categorias habilitadas + os feeds do usuário,
/// agrupados em pastas por categoria. [folderName] traduz a categoria.
String opmlForExport({
  required List<UserFeed> userFeeds,
  required RssSettings settings,
  required String Function(RssCategory) folderName,
}) {
  final feeds = <OpmlFeed>[
    for (final f in rssFeeds)
      if (settings.isEnabled(f.category))
        OpmlFeed(
            title: f.sourceName, url: f.url, folder: folderName(f.category)),
    for (final u in userFeeds)
      OpmlFeed(title: u.title, url: u.url, folder: folderName(u.category)),
  ];
  return writeOpml(feeds);
}

import 'package:dl_news/domain/opml/opml_service.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_settings.dart';
import 'package:dl_news/domain/rss/user_feed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('import ignora URLs do catálogo e detecta o tipo', () {
    var n = 0;
    final feeds = userFeedsFromOpml('''
<opml version="2.0"><body>
  <outline text="Verge" xmlUrl="${rssFeeds.first.url}"/>
  <outline text="Rust" xmlUrl="https://www.reddit.com/r/rust/.rss"/>
  <outline text="Blog" xmlUrl="https://blog.example.com/feed"/>
</body></opml>''', RssCategory.tecnologia, newId: () => 'id${n++}');
    expect(feeds.map((f) => f.kind), [FeedKind.reddit, FeedKind.rss]);
    expect(feeds.first.category, RssCategory.tecnologia);
    expect(feeds.map((f) => f.id), ['id0', 'id1']);
  });

  test('export inclui catálogo habilitado e feeds do usuário', () {
    final xml = opmlForExport(
      userFeeds: const [
        UserFeed(
            id: '1',
            url: 'https://blog.example.com/feed',
            title: 'Blog',
            kind: FeedKind.rss,
            category: RssCategory.brasil),
      ],
      settings: const RssSettings(enabledCategories: [RssCategory.brasil]),
      folderName: (c) => c.name,
    );
    expect(xml, contains('https://blog.example.com/feed'));
    expect(xml, contains('poder360'));
    expect(xml, isNot(contains('arstechnica')));
  });
}

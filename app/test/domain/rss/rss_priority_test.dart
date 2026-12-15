import 'package:dl_news/data/remote/rss_parser.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:dl_news/domain/rss/rss_providers.dart';
import 'package:dl_news/domain/rss/rss_settings.dart';
import 'package:dl_news/domain/rss/rss_sort.dart';
import 'package:dl_news/domain/rss/user_feed.dart';
import 'package:flutter_test/flutter_test.dart';

RssItem _item(String title, RssCategory category, DateTime at) => RssItem(
      category: category,
      sourceName: 's',
      title: title,
      link: 'https://x/$title',
      publishedAt: at,
    );

void main() {
  final today = DateTime(2026, 12, 14, 12);
  final yesterday = DateTime(2026, 12, 13, 12);
  final items = [
    _item('brasil', RssCategory.brasil, today),
    _item('petrolina', RssCategory.petrolina, today),
    _item('vaga de Emprégo', RssCategory.brasil, today),
    _item('antiga', RssCategory.petrolina, yesterday),
  ];

  List<String> titles(List<RssItem> l) => [for (final i in l) i.title];

  test('palavra-chave, depois categoria, dentro de cada dia', () {
    final out = prioritizeRssItems(items,
        categories: [RssCategory.petrolina],
        keywords: ['emprego'],
        byDay: true);

    expect(titles(out), ['vaga de Emprégo', 'petrolina', 'brasil', 'antiga']);
  });

  test('sem byDay a categoria passa na frente da data', () {
    final out = prioritizeRssItems(items, categories: [RssCategory.petrolina]);

    expect(titles(out).take(2), ['petrolina', 'antiga']);
  });

  test('prioridade e fontes sobrevivem à serialização', () {
    const settings = RssSettings(
      enabledCategories: RssCategory.values,
      disabledFeeds: {'a'},
      removedFeeds: {'b'},
      priorityCategories: [RssCategory.juazeiro, RssCategory.brasil],
      priorityKeywords: ['x'],
    );
    final back = RssSettings.defaults
        .withExtras(settings.encodeSources(), settings.encodePriority());

    expect(back.priorityCategories, settings.priorityCategories);
    expect(back.priorityKeywords, ['x']);
    expect(back.isFeedActive('a'), isFalse);
    expect(back.isFeedActive('b'), isFalse);
    expect(RssSettings.defaults.withExtras('[', null).removedFeeds, isEmpty);
  });

  test('fonte desativada é escondida; homônima ativa não', () {
    final g1 = rssFeeds.firstWhere((f) => f.sourceName == 'G1 Petrolina');
    final google =
        rssFeeds.firstWhere((f) => f.category == RssCategory.petrolina);
    final hidden = hiddenSources(
      RssSettings.defaults.copyWith(disabledFeeds: {g1.url, google.url}),
      const [
        UserFeed(
          id: '1',
          url: 'u',
          title: 'Google News',
          kind: FeedKind.rss,
          category: RssCategory.petrolina,
        ),
      ],
    );

    expect(hidden, {'petrolina|G1 Petrolina'});
  });

  test('parser acha a capa em media:*, enclosure e <img>', () {
    const xml = '<rss xmlns:media="m" version="2.0"><channel>'
        '<item><title>a</title><link>https://x/a</link>'
        '<media:content url="https://i/a.jpg" medium="image"/></item>'
        '<item><title>b</title><link>https://x/b</link>'
        '<enclosure url="https://i/b.jpg" type="image/jpeg"/></item>'
        '<item><title>c</title><link>https://x/c</link>'
        '<description>&lt;p&gt;&lt;img src="/c.jpg"&gt;</description></item>'
        '</channel></rss>';
    final out =
        RssParser(category: RssCategory.brasil, sourceName: 's').parse(xml);

    expect([for (final i in out) i.imageUrl],
        ['https://i/a.jpg', 'https://i/b.jpg', 'https://x/c.jpg']);
  });

  test('canal do YouTube por @nome', () {
    expect(FeedPresets.youtubeChannelPage('@redeGN'),
        'https://www.youtube.com/@redeGN');
    expect(FeedPresets.youtubeChannelPage('https://evil.com/@x'), isNull);
    expect(
      FeedPresets.youtubeChannelId('…?channel_id=UCg8vW0URfzUg2SqFF1vOhaw"'),
      'UCg8vW0URfzUg2SqFF1vOhaw',
    );
  });
}

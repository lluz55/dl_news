import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/rss_article_local_repository.dart';
import 'package:dl_news/data/local/user_feeds_local_repository.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:dl_news/domain/rss/user_feed.dart';
import 'package:flutter_test/flutter_test.dart';

UserFeed _f(String id, String url) => UserFeed(
      id: id,
      url: url,
      title: 'T $id',
      kind: FeedKind.reddit,
      category: RssCategory.tecnologia,
    );

void main() {
  late AppDatabase db;
  setUp(() async => db = await AppDatabase.openInMemory());
  tearDown(() => db.close());

  test('addNew ignora URLs repetidas e conhecidas; toggle e delete', () async {
    final repo = UserFeedsLocalRepository(db);
    final added = await repo.addNew(
      [
        _f('1', 'https://a'),
        _f('2', 'https://a'),
        _f('3', 'https://b'),
        _f('4', 'https://c')
      ],
      known: {'https://c'},
    );
    expect(added, 2);
    var feeds = await repo.watchFeeds().first;
    expect(feeds.map((f) => f.url), ['https://a', 'https://b']);
    expect(feeds.first.kind, FeedKind.reddit);
    expect(feeds.first.category, RssCategory.tecnologia);
    await repo.setEnabled('1', false);
    feeds = await repo.watchFeeds().first;
    expect(feeds.first.enabled, isFalse);
    await repo.delete('1');
    expect((await repo.watchFeeds().first).map((f) => f.id), ['3']);
    expect(await repo.addNew([_f('9', 'https://a')]), 1);
  });

  test('itens RSS guardam e leem metadados de mídia (podcast)', () async {
    final repo = RssArticleLocalRepository(db);
    await repo.upsertAll([
      RssItem(
        category: RssCategory.tecnologia,
        sourceName: 'Pod',
        title: 'Ep 1',
        link: 'https://pod/1',
        publishedAt: DateTime.utc(2026, 1, 1),
        mediaUrl: 'https://pod/1.mp3',
        mediaType: 'audio/mpeg',
        durationSeconds: 1830,
      ),
    ], DateTime(2026, 1, 1));
    final item = await repo.watchItem('https://pod/1').first;
    expect(item!.isPodcast, isTrue);
    expect(item.durationSeconds, 1830);
  });
}

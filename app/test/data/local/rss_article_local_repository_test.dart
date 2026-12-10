import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/rss_article_local_repository.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:flutter_test/flutter_test.dart';

RssItem _item(String link, {RssCategory cat = RssCategory.brasil, int? day}) =>
    RssItem(
      category: cat,
      sourceName: 'Fonte',
      title: 'Título $link',
      link: link,
      publishedAt: day == null ? null : DateTime.utc(2026, 1, day),
    );

void main() {
  late AppDatabase db;
  late RssArticleLocalRepository repo;

  setUp(() async {
    db = await AppDatabase.openInMemory();
    repo = RssArticleLocalRepository(db);
  });
  tearDown(() => db.close());

  test('upsert ordena por data e filtra por categoria', () async {
    await repo.upsertAll([
      _item('a', day: 1),
      _item('b', day: 3),
      _item('c'),
      _item('d', cat: RssCategory.tecnologia, day: 5),
    ], DateTime(2026, 1, 5));
    final items = await repo.watchItems([RssCategory.brasil]).first;
    expect(items.map((i) => i.link), ['b', 'a', 'c']);
  });

  test('re-agregar preserva saved e content; poda ignora salvos', () async {
    await repo.upsertAll([_item('a'), _item('b')], DateTime(2026, 1, 1));
    await repo.setSaved('a', true);
    await repo.setContent('a', 'texto');
    await repo.upsertAll([_item('a')], DateTime(2026, 1, 1));

    final a = await repo.watchItem('a').first;
    expect(a!.saved, isTrue);
    expect(a.content, 'texto');

    await repo.pruneUnsaved(DateTime(2026, 2, 1));
    final saved = await repo.watchSaved().first;
    expect(saved.map((i) => i.link), ['a']);
    expect(await repo.watchItem('b').first, isNull);
  });
}

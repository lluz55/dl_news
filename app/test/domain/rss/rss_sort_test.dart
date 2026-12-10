import 'package:dl_news/domain/rank/rank_model.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:dl_news/domain/rss/rss_sort.dart';
import 'package:flutter_test/flutter_test.dart';

RssItem it(String id, [String title = 't']) => RssItem(
    category: RssCategory.brasil,
    sourceName: 'S',
    title: title,
    link: id,
    publishedAt: null);

void main() {
  final items = [it('a'), it('b'), it('c'), it('d')];

  test('recent mantém a ordem', () {
    expect(
        sortRssItems(items, RssSort.recent, llmScores: {'b': 90})
            .map((i) => i.id),
        ['a', 'b', 'c', 'd']);
  });

  test('relevant: notas da LLM primeiro, sem nota ao final em ordem original',
      () {
    final r =
        sortRssItems(items, RssSort.relevant, llmScores: {'c': 80, 'b': 95});
    expect(r.map((i) => i.id), ['b', 'c', 'a', 'd']);
  });

  test('forYou usa o modelo local e combina com a LLM', () {
    final model = RankModel.train([
      for (var i = 0; i < 4; i++)
        (features: rankFeatures('rust compiler', 'S'), positive: true),
      for (var i = 0; i < 4; i++)
        (features: rankFeatures('novela fofoca', 'S'), positive: false),
    ]);
    final list = [it('x', 'novela fofoca'), it('y', 'rust compiler')];
    final r = sortRssItems(list, RssSort.forYou, model: model);
    expect(r.first.id, 'y');
    expect(
        rssItemScore(list[1], RssSort.forYou,
            model: model, llmScores: {'y': 100}),
        greaterThan(rssItemScore(list[1], RssSort.forYou, model: model)!));
  });

  test('forYou sem modelo nem LLM não reordena', () {
    expect(sortRssItems(items, RssSort.forYou).map((i) => i.id),
        ['a', 'b', 'c', 'd']);
  });
}

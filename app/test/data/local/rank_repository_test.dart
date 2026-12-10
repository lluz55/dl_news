import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/rank_repository.dart';
import 'package:dl_news/data/local/search_index_repository.dart';
import 'package:dl_news/domain/rank/rank_model.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retreina com salvos como positivos e antigos não lidos como negativos',
      () async {
    final db = await LocalIndexDatabase.openInMemory();
    final index = SearchIndexRepository(db);
    final old = DateTime.now().subtract(const Duration(days: 10));
    await index.upsert([
      for (final t in [
        'rust compiler speed',
        'rust async runtime',
        'rust crates news',
        'rust borrow checker'
      ])
        SearchDoc(
            source: SearchSource.hn,
            itemId: t,
            title: t,
            label: 'Hacker News',
            publishedAt: old),
      for (final t in [
        'novela capitulo final',
        'celebridade casamento',
        'futebol rodada resultado',
        'novela fofoca celebridade',
        'futebol campeonato rodada'
      ])
        SearchDoc(
            source: SearchSource.rss,
            itemId: t,
            title: t,
            label: 'Tabloide',
            publishedAt: old),
    ]);
    final repo = RankRepository(db);
    final model = await repo.retrain(explicitPositiveKeys: {
      for (final t in [
        'rust compiler speed',
        'rust async runtime',
        'rust crates news',
        'rust borrow checker'
      ])
        'hn|$t',
    });
    expect(model.isTrained, isTrue);
    expect(model.score(rankFeatures('rust release', 'Hacker News')),
        greaterThan(65));
    expect(model.score(rankFeatures('novela', 'Tabloide')), lessThan(35));

    final loaded = await repo.load();
    expect(loaded.isTrained, isTrue);
    expect(loaded.score(rankFeatures('rust release', 'Hacker News')),
        model.score(rankFeatures('rust release', 'Hacker News')));
    await db.close();
  });

  test('índice gera tags automáticas e permite buscar por tag', () async {
    final db = await LocalIndexDatabase.openInMemory();
    final index = SearchIndexRepository(db);
    await index.upsert(const [
      SearchDoc(
        source: SearchSource.rss,
        itemId: 'a',
        title: 'Computador quantum chega ao mercado',
        body: 'Empresa apresenta computador quantum comercial',
      ),
      SearchDoc(
          source: SearchSource.rss,
          itemId: 'b',
          title: 'Mercado de futebol aquecido'),
    ]);
    final tags = await index.tagsOf(SearchSource.rss, 'a');
    expect(tags, contains('quantum'));
    final hits = await index.itemsWithTag('quantum');
    expect(hits.map((h) => h.itemId), ['a']);
    expect((await index.topTags()).any((t) => t.tag == 'quantum'), isTrue);
    await index.remove(SearchSource.rss, ['a']);
    expect(await index.tagsOf(SearchSource.rss, 'a'), isEmpty);
    await db.close();
  });
}

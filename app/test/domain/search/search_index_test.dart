import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/search_index_repository.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final noFts in [false, true]) {
    group(noFts ? 'fallback LIKE' : 'FTS5', () {
      late LocalIndexDatabase db;
      late SearchIndexRepository repo;

      setUp(() async {
        db = await LocalIndexDatabase.openInMemory(forceNoFts: noFts);
        repo = SearchIndexRepository(db);
        await repo.upsert(const [
          SearchDoc(
            source: SearchSource.rss,
            itemId: 'https://a/1',
            title: 'Inteligência artificial no sertão',
            body: 'Petrolina recebe centro de dados',
          ),
          SearchDoc(
            source: SearchSource.hn,
            itemId: '42',
            title: 'Show HN: a fast parser',
          ),
        ]);
      });
      tearDown(() => db.close());

      test('detecta FTS conforme o banco', () {
        expect(db.hasFts, !noFts);
      });

      test('acha por título e corpo, AND entre termos', () async {
        expect((await repo.search('parser')).single.itemId, '42');
        expect((await repo.search('petrolina dados')).single.source,
            SearchSource.rss);
        expect(await repo.search('petrolina parser'), isEmpty);
      });

      test('upsert substitui e remove apaga', () async {
        await repo.upsert(const [
          SearchDoc(source: SearchSource.hn, itemId: '42', title: 'Outro'),
        ]);
        expect(await repo.search('parser'), isEmpty);
        expect((await repo.search('outro')).length, 1);
        await repo.remove(SearchSource.hn, ['42']);
        expect(await repo.count(), 1);
      });

      test('entrada com sintaxe FTS não quebra', () async {
        expect(await repo.search('"" OR * ( )'), isEmpty);
      });
    });
  }

  test('FTS5 ignora acentos', () async {
    final db = await LocalIndexDatabase.openInMemory();
    final repo = SearchIndexRepository(db);
    await repo.upsert(const [
      SearchDoc(source: SearchSource.rss, itemId: 'x', title: 'Ação rápida'),
    ]);
    expect((await repo.search('acao')).length, db.hasFts ? 1 : 0);
    await db.close();
  });

  test('SearchHit.location por fonte', () {
    const h = SearchHit(
        source: SearchSource.tabnews, itemId: 'u/s', title: '', snippet: '');
    expect(h.location, '/stories/tabnews/u/s');
  });
}

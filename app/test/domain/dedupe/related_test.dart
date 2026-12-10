import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/search_index_repository.dart';
import 'package:dl_news/domain/dedupe/dedupe_providers.dart';
import 'package:dl_news/domain/dedupe/dedupe.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime.utc(2026, 12, 9, 10);
  late LocalIndexDatabase db;
  late SearchIndexRepository repo;

  setUp(() async {
    db = await LocalIndexDatabase.openInMemory();
    repo = SearchIndexRepository(db);
    await repo.upsert([
      SearchDoc(
        source: SearchSource.rss,
        itemId: 'https://g1.com/n/1?utm_source=x',
        title: 'Novo chip da Apple chega ao Brasil',
        url: 'https://g1.com/n/1?utm_source=x',
        publishedAt: day,
      ),
      SearchDoc(
        source: SearchSource.hn,
        itemId: '7',
        title: 'Show HN: outra coisa',
        url: 'https://www.g1.com/n/1/',
        publishedAt: day.add(const Duration(days: 3)),
      ),
      SearchDoc(
        source: SearchSource.tabnews,
        itemId: 'u/novo-chip',
        title: 'Novo chip da Apple chega ao Brasil!',
        publishedAt: day,
      ),
      SearchDoc(
        source: SearchSource.rss,
        itemId: 'https://x.com/z',
        title: 'Assunto totalmente diferente',
        url: 'https://x.com/z',
        publishedAt: day,
      ),
    ]);
  });
  tearDown(() => db.close());

  test('relatedTo acha por URL canônica e por título no mesmo dia', () async {
    final r = await repo.relatedTo(
        SearchSource.rss, 'https://g1.com/n/1?utm_source=x');
    expect(r.map((e) => e.id).toSet(), {'7', 'u/novo-chip'});
  });

  test('sem relação retorna vazio; item desconhecido também', () async {
    expect(await repo.relatedTo(SearchSource.rss, 'https://x.com/z'), isEmpty);
    expect(await repo.relatedTo(SearchSource.hn, 'nope'), isEmpty);
  });

  test('remove também apaga o link', () async {
    await repo.remove(SearchSource.hn, ['7']);
    final r = await repo.relatedTo(
        SearchSource.rss, 'https://g1.com/n/1?utm_source=x');
    expect(r.map((e) => e.id), ['u/novo-chip']);
  });

  test('collapseDuplicates mantém o primeiro de cada grupo', () async {
    final items = ['a', 'b', 'c'];
    final urls = {
      'a': 'https://s.com/1',
      'b': 'https://www.s.com/1/',
      'c': 'https://s.com/2'
    };
    final out = await collapseDuplicates<String>(
      items,
      (i) => DedupeItem(
          source: SearchSource.rss,
          id: i,
          title: 'tt $i',
          url: urls[i],
          day: 1),
    );
    expect(out, ['a', 'c']);
  });
}

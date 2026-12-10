import 'package:dl_news/domain/dedupe/dedupe.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:flutter_test/flutter_test.dart';

DedupeItem item(String id, String title,
        {String? url, int day = 100, SearchSource s = SearchSource.rss}) =>
    DedupeItem(source: s, id: id, title: title, url: url, day: day);

void main() {
  group('canonicalUrl', () {
    test('remove www, utm, fragmento, barra final e esquema', () {
      expect(
        canonicalUrl('http://www.Example.com/a/b/?utm_source=x&fbclid=1#top'),
        'example.com/a/b',
      );
      expect(canonicalUrl('https://example.com/a/b'), 'example.com/a/b');
    });

    test('mantém e ordena parâmetros relevantes', () {
      expect(canonicalUrl('https://x.com/p?b=2&a=1&utm_medium=z'),
          'x.com/p?a=1&b=2');
    });

    test('inválida ou não-http retorna null', () {
      expect(canonicalUrl(null), isNull);
      expect(canonicalUrl('mailto:a@b.c'), isNull);
      expect(canonicalUrl('não é url'), isNull);
    });
  });

  group('similaridade de título', () {
    test('mesmo título com pontuação/acento é ≥ 0,8', () {
      final a = titleTrigrams('Governo anuncia novo programa de internet!');
      final b = titleTrigrams('governo anuncia novo programa de internet');
      expect(jaccard(a, b), greaterThanOrEqualTo(titleSimilarityThreshold));
    });

    test('títulos diferentes ficam abaixo', () {
      expect(
        jaccard(titleTrigrams('Chuva forte em Petrolina'),
            titleTrigrams('Novo processador anunciado pela AMD')),
        lessThan(0.3),
      );
    });
  });

  group('groupDuplicates', () {
    test('agrupa por URL canônica entre fontes, mesmo em dias diferentes', () {
      final groups = groupDuplicates([
        item('a', 'Título A',
            url: 'https://www.site.com/n/1?utm_source=x', day: 1),
        item('42', 'Outro título',
            url: 'http://site.com/n/1/', day: 5, s: SearchSource.hn),
        item('z', 'Sem relação', url: 'https://outro.com/'),
      ]);
      expect(groups.length, 1);
      expect(groups.single.map((i) => i.id), ['a', '42']);
    });

    test('fallback por título só no mesmo dia', () {
      const t = 'Apple lança novo iPhone com tela dobrável';
      final same = groupDuplicates([item('1', t), item('2', '$t.')]);
      expect(same.length, 1);
      final other = groupDuplicates([item('1', t), item('2', t, day: 101)]);
      expect(other, isEmpty);
    });

    test('transitividade e índices para compute', () {
      final items = [
        item('1', 'x', url: 'https://a.com/1'),
        item('2', 'y', url: 'https://www.a.com/1/'),
        item('3', 'z', url: 'https://a.com/1?utm_x=1'),
        item('4', 'único w q'),
      ];
      expect(groupDuplicateIndices(items), [
        [0, 1, 2],
      ]);
    });
  });
}

import 'package:dl_news/data/remote/rss_parser.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RssParser RSS 2.0', () {
    const xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:dc="http://purl.org/dc/elements/1.1/"
     xmlns:content="http://purl.org/rss/1.0/modules/content/">
  <channel>
    <title>G1</title>
    <item>
      <title>Notícia &amp; teste</title>
      <link>https://example.com/noticia-1</link>
      <pubDate>Wed, 09 Sep 2026 21:07:27 +0000</pubDate>
      <description>&lt;p&gt;Resumo &amp; explicação&lt;/p&gt;</description>
    </item>
    <item>
      <title>Sem data</title>
      <link>https://example.com/noticia-2</link>
    </item>
    <item>
      <link>https://example.com/sem-titulo</link>
    </item>
  </channel>
</rss>''';

    test('extrai título/link/data/resumo; descarta item sem título', () {
      final items = RssParser(
        category: RssCategory.brasil,
        sourceName: 'G1',
      ).parse(xml);

      expect(items, hasLength(2));
      final first = items.first;
      expect(first.title, 'Notícia & teste');
      expect(first.link, 'https://example.com/noticia-1');
      expect(first.publishedAt, DateTime.utc(2026, 9, 9, 21, 7, 27));
      expect(first.summary, 'Resumo & explicação');
      expect(first.category, RssCategory.brasil);
      expect(first.sourceName, 'G1');
      expect(items.last.publishedAt, isNull);
      expect(items.last.summary, isNull);
    });

    test('retorna lista vazia para XML inválido', () {
      final items = RssParser(
        category: RssCategory.brasil,
        sourceName: 'x',
      ).parse('<rss><channel>');
      expect(items, isEmpty);
    });

    test('retorna lista vazia para formato desconhecido', () {
      final items = RssParser(
        category: RssCategory.brasil,
        sourceName: 'x',
      ).parse('<html><body>404</body></html>');
      expect(items, isEmpty);
    });
  });

  group('RssParser Atom', () {
    const xml = '''
<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>The Verge</title>
  <entry>
    <title>Post Atom</title>
    <link rel="alternate" href="https://example.com/atom-1"/>
    <link rel="self" href="https://example.com/feed"/>
    <published>2026-09-12T14:04:02Z</published>
    <summary>Resumo simples</summary>
  </entry>
</feed>''';

    test('extrai entry com link alternate e published', () {
      final items = RssParser(
        category: RssCategory.tecnologia,
        sourceName: 'The Verge',
      ).parse(xml);

      expect(items, hasLength(1));
      expect(items.single.title, 'Post Atom');
      expect(items.single.link, 'https://example.com/atom-1');
      expect(items.single.publishedAt, DateTime.utc(2026, 9, 12, 14, 4, 2));
      expect(items.single.summary, 'Resumo simples');
    });
  });

  group('_parseRfc822 via pubDate', () {
    test('offset negativo converte para UTC corretamente', () {
      const xml = '''
<rss version="2.0"><channel><item>
  <title>t</title><link>l</link>
  <pubDate>Wed, 09 Sep 2026 18:07:27 -0300</pubDate>
</item></channel></rss>''';
      final items =
          RssParser(category: RssCategory.brasil, sourceName: 'x').parse(xml);
      expect(items.single.publishedAt, DateTime.utc(2026, 9, 9, 21, 7, 27));
    });
  });

  group('RssParser RDF/DC (RSS 1.0)', () {
    const xml = '''
<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
         xmlns="http://purl.org/rss/1.0/">
  <item rdf:about="https://example.com/rdf-1">
    <title>Item RDF</title>
    <link>https://example.com/rdf-1</link>
  </item>
</rdf:RDF>''';

    test('extrai item RDF', () {
      final items =
          RssParser(category: RssCategory.juazeiro, sourceName: 'blog')
              .parse(xml);
      expect(items, hasLength(1));
      expect(items.single.title, 'Item RDF');
      expect(items.single.link, 'https://example.com/rdf-1');
    });
  });
}

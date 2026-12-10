import 'package:dl_news/domain/opml/opml.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sample = '''<?xml version="1.0"?>
<opml version="2.0"><head><title>x</title></head><body>
  <outline text="Tech">
    <outline type="rss" text="Ars" xmlUrl="https://ars.com/feed"/>
    <outline type="rss" text="Dup" xmlUrl="https://ars.com/feed"/>
  </outline>
  <outline type="rss" title="Solto" xmlUrl="http://solto.org/rss"/>
  <outline type="rss" text="Ruim" xmlUrl="ftp://x/y"/>
</body></opml>''';

  test('parse achata pastas, ignora inválidas e duplicadas', () {
    final feeds = parseOpml(sample);
    expect(feeds.map((f) => f.url),
        ['https://ars.com/feed', 'http://solto.org/rss']);
    expect(feeds.first.folder, 'Tech');
    expect(feeds.last.folder, isNull);
    expect(feeds.last.title, 'Solto');
  });

  test('write → parse faz round-trip', () {
    final out = writeOpml(const [
      OpmlFeed(title: 'A & B', url: 'https://a.com/f?x=1&y=2', folder: 'Pasta'),
      OpmlFeed(title: 'C', url: 'https://c.com/f'),
    ]);
    final back = parseOpml(out);
    expect(back.length, 2);
    expect(back.firstWhere((f) => f.folder == 'Pasta').title, 'A & B');
    expect(back.firstWhere((f) => f.folder == 'Pasta').url,
        'https://a.com/f?x=1&y=2');
  });

  test('não-OPML e XML inválido lançam', () {
    expect(() => parseOpml('<rss/>'), throwsA(isA<OpmlFormatException>()));
    expect(() => parseOpml('<opml'), throwsA(isA<OpmlFormatException>()));
  });
}

import 'package:dl_news/domain/share/shared_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extractSharedUrl pega a 1ª URL e tira pontuação final', () {
    expect(extractSharedUrl('Olha isso https://exemplo.com/a?b=1, legal'),
        'https://exemplo.com/a?b=1');
    expect(extractSharedUrl('(veja http://x.org/p)'), 'http://x.org/p');
    expect(extractSharedUrl('sem link'), isNull);
    expect(extractSharedUrl(null), isNull);
    expect(extractSharedUrl('ftp://x.org/a'), isNull);
  });

  test('extractPageTitle prefere og:title e decodifica entidades', () {
    expect(
      extractPageTitle('<head><title>Fallback</title>'
          '<meta property="og:title" content="A &amp; B"></head>'),
      'A & B',
    );
    expect(extractPageTitle('<title>\n  Só   título \n</title>'), 'Só título');
    expect(extractPageTitle('<p>nada</p>'), isNull);
  });
}

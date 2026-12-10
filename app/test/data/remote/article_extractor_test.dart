import 'package:dl_news/data/remote/article_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const para = 'Lorem ipsum dolor sit amet, consectetur adipiscing elit, '
      'sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.';

  test('extrai parágrafos do <article>, ignorando script/nav', () {
    final html = '<html><body><nav><p>$para menu</p></nav>'
        '<script>var x = "<p>$para</p>";</script>'
        '<article><h2>Subtítulo</h2>'
        '${List.generate(5, (i) => '<p>$i $para &amp; mais</p>').join()}'
        '<p>curto</p></article></body></html>';
    final text = extractArticleText(html)!;
    final blocks = text.split('\n\n');
    expect(blocks.first, 'Subtítulo');
    expect(blocks, hasLength(6));
    expect(text, isNot(contains('menu')));
    expect(text, contains('& mais'));
    expect(text, isNot(contains('curto')));
  });

  test('página sem matéria (redirect/SPA) retorna null', () {
    expect(
        extractArticleText('<html><body><p>Redirecionando…</p></body></html>'),
        isNull);
  });
}

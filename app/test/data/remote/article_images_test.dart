import 'package:dl_news/data/remote/article_images.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('og:image primeiro, relativas resolvidas, lixo descartado', () {
    const html = '''
<html><head><meta property="og:image" content="https://cdn.x.com/og.jpg"></head><body>
<nav><img src="/logo.png"></nav>
<article>
  <img src="/img/a.jpg" width="800">
  <img src="pixel.gif" width="1" height="1">
  <img data-src="//cdn.x.com/lazy.webp" src="data:image/gif;base64,AAA">
  <img src="/icon.svg">
  <img src="/img/a.jpg">
</article></body></html>''';
    final r = extractArticleImages(html, baseUrl: 'https://x.com/post/1');
    expect(r, [
      'https://cdn.x.com/og.jpg',
      'https://x.com/img/a.jpg',
      'https://cdn.x.com/lazy.webp',
    ]);
  });

  test('respeita o máximo', () {
    final html =
        '<article>${List.generate(10, (i) => '<img src="/$i.jpg">').join()}</article>';
    expect(
        extractArticleImages(html, baseUrl: 'https://x.com', max: 3).length, 3);
  });
}

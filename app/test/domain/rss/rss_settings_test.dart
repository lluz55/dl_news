import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RssSettings.decode/encode', () {
    test('coluna ausente cai no default (tudo ligado)', () {
      expect(RssSettings.decode(null), RssSettings.defaults);
      expect(RssSettings.decode(null).enabledCategories, RssCategory.values);
    });

    test('round-trip preserva categorias', () {
      const settings = RssSettings(
        enabledCategories: [RssCategory.petrolina, RssCategory.tecnologia],
      );
      expect(RssSettings.decode(RssSettings.encode(settings)).enabledCategories,
          settings.enabledCategories);
    });

    test('string inválida cai no default', () {
      expect(RssSettings.decode('{isso não é json'), RssSettings.defaults);
    });

    test('nomes desconhecidos são descartados; lista vazia é válida', () {
      final decoded = RssSettings.decode('["marte","brasil"]');
      expect(decoded.enabledCategories, [RssCategory.brasil]);
      expect(RssSettings.decode('[]').enabledCategories, isEmpty);
    });
  });

  group('catálogo rssFeeds', () {
    test('toda categoria tem ao menos uma fonte', () {
      for (final category in RssCategory.values) {
        expect(feedsFor(category), isNotEmpty,
            reason: 'categoria $category sem feed');
      }
    });

    test('URLs são únicas', () {
      final urls = rssFeeds.map((f) => f.url).toSet();
      expect(urls, hasLength(rssFeeds.length));
    });
  });
}

import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/rss_article_local_repository.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:dl_news/domain/share/share_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RssArticleLocalRepository repo;
  setUp(() async {
    db = await AppDatabase.openInMemory();
    repo = RssArticleLocalRepository(db);
  });
  tearDown(() => db.close());

  test('importa o link como salvo, só visível em Salvos, com título e texto',
      () async {
    final para =
        'Parágrafo suficientemente longo para ser considerado texto da matéria, com detalhes. ' *
            2;
    final svc = ShareImportService(
      articles: repo,
      fetchHtml: (_) async =>
          '<title>Título da página</title><article><p>$para</p><p>$para</p><p>$para</p><p>$para</p></article>',
    );
    final id = await svc.importText('Veja: https://blog.example.com/post/1!');
    expect(id, 'https://blog.example.com/post/1');

    final saved = await repo.watchSaved().first;
    expect(saved.single.title, 'Título da página');
    expect(saved.single.content, contains('Parágrafo suficientemente'));
    expect(saved.single.saved, isTrue);
    for (final c in RssCategory.values) {
      expect(await repo.watchItems([c]).first, isEmpty, reason: c.name);
    }
  });

  test('sem URL não faz nada; rede falhando mantém o link salvo', () async {
    final svc = ShareImportService(
      articles: repo,
      fetchHtml: (_) async => throw Exception('offline'),
    );
    expect(await svc.importText('só texto'), isNull);
    expect(await repo.watchSaved().first, isEmpty);
    await svc.importText('https://x.org/a');
    final saved = await repo.watchSaved().first;
    expect(saved.single.title, 'https://x.org/a');
    expect(saved.single.content, isNull);
  });

  test('item tipado: RssItem de salvo compartilhado', () async {
    final RssItem? none = await repo.watchItem('nada').first;
    expect(none, isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/domain/tabnews/post.dart';

void main() {
  test('fromJson decodifica um post com URL externa', () {
    final post = TabNewsPost.fromJson({
      'id': 'fb878a32-5bf8-4b64-9abf-745fdb84bced',
      'slug': 'seria-possivel-criar-o-silicon-valley-digital',
      'title': 'Seria possível criar o Silicon Valley digital?',
      'owner_username': 'ryansldev',
      'tabcoins': 1,
      'children_deep_count': 0,
      'published_at': '2026-07-14T11:48:37.421Z',
      'source_url': 'https://example.com/artigo',
    });

    expect(post.id, 'fb878a32-5bf8-4b64-9abf-745fdb84bced');
    expect(post.slug, 'seria-possivel-criar-o-silicon-valley-digital');
    expect(post.title, 'Seria possível criar o Silicon Valley digital?');
    expect(post.ownerUsername, 'ryansldev');
    expect(post.tabcoins, 1);
    expect(post.childrenDeepCount, 0);
    expect(post.sourceUrl, 'https://example.com/artigo');
    expect(post.urlHost, 'example.com');
    expect(post.body, isNull);
  });

  test('fromJson decodifica um post com corpo (detail)', () {
    final post = TabNewsPost.fromJson({
      'id': '3d9ee3a5-3bbd-4ca5-a051-f740da7f437c',
      'slug': 'o-claude-code-consome-muito-no-contexto-inicial',
      'title': 'O Claude Code consome muito no contexto inicial',
      'owner_username': 'rafael',
      'tabcoins': 10,
      'children_deep_count': 2,
      'published_at': '2026-07-13T15:20:14.217Z',
      'body': '<p>Conteúdo do post</p>',
      'source_url': null,
    });

    expect(post.body, contains('Conteúdo do post'));
    expect(post.sourceUrl, isNull);
    expect(post.urlHost, isNull);
  });

  test('fromJson usa created_at quando published_at é nulo', () {
    final post = TabNewsPost.fromJson({
      'id': 'abc',
      'slug': 'teste',
      'title': 'Teste',
      'owner_username': 'user',
      'tabcoins': 0,
      'children_deep_count': 0,
      'created_at': '2026-07-14T10:00:00.000Z',
    });

    expect(post.publishedAt.year, 2026);
  });

  test('urlHost é null para URL inválida', () {
    final post = TabNewsPost.fromJson({
      'id': 'x',
      'slug': 'x',
      'title': 'x',
      'owner_username': 'x',
      'tabcoins': 0,
      'children_deep_count': 0,
      'published_at': '2026-07-14T10:00:00.000Z',
      'source_url': 'não é uma url',
    });

    expect(post.urlHost, isNull);
  });
}

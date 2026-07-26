import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dl_news/data/remote/tabnews_api_client.dart';

void main() {
  test('fetchContents decodifica a lista de posts', () async {
    final client = TabNewsApiClient(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'https://www.tabnews.com.br/api/v1/contents'
          '?page=1&per_page=30&strategy=relevant',
        );
        return http.Response(
          '[{"id":"abc","slug":"teste","title":"Post","owner_username":"user",'
          '"tabcoins":1,"children_deep_count":0,"published_at":"2026-01-01T00:00:00.000Z"}]',
          200,
        );
      }),
    );

    final list = await client.fetchContents();
    expect(list.length, 1);
    expect(list.first['title'], 'Post');
  });

  test('fetchPost decodifica o JSON do post', () async {
    final client = TabNewsApiClient(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'https://www.tabnews.com.br/api/v1/contents/user/meu-post',
        );
        return http.Response(
          '{"id":"abc","slug":"meu-post","title":"Meu Post",'
          '"owner_username":"user","tabcoins":5,"children_deep_count":2,'
          '"published_at":"2026-01-01T00:00:00.000Z","body":"<p>corpo</p>"}',
          200,
        );
      }),
    );

    final json = await client.fetchPost('user', 'meu-post');
    expect(json['title'], 'Meu Post');
    expect(json['body'], contains('corpo'));
  });

  test('fetchChildren decodifica lista de comentários', () async {
    final client = TabNewsApiClient(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'https://www.tabnews.com.br/api/v1/contents/user/meu-post/children',
        );
        return http.Response(
          '[{"id":"c1","owner_username":"user2","body":"<p>comentário</p>",'
          '"published_at":"2026-01-01T00:00:00.000Z","children":[],"tabcoins":1}]',
          200,
        );
      }),
    );

    final list = await client.fetchChildren('user', 'meu-post');
    expect(list.length, 1);
    expect(list.first['id'], 'c1');
  });

  test('status HTTP diferente de 200 lança TabNewsApiException', () async {
    final client = TabNewsApiClient(
      client: MockClient((request) async => http.Response('', 500)),
    );

    expect(() => client.fetchContents(), throwsA(isA<TabNewsApiException>()));
  });
}

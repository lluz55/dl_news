import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dl_news/data/remote/hn_api_client.dart';

void main() {
  test('fetchTopStoryIds decodifica a lista de ids', () async {
    final client = HnApiClient(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'https://hacker-news.firebaseio.com/v0/topstories.json',
        );
        return http.Response('[1,2,3]', 200);
      }),
    );

    expect(await client.fetchTopStoryIds(), [1, 2, 3]);
  });

  test('fetchItem decodifica o JSON do item', () async {
    final client = HnApiClient(
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          'https://hacker-news.firebaseio.com/v0/item/42.json',
        );
        return http.Response(
          '{"id":42,"title":"Olá","by":"fulano","score":10,"descendants":2,'
          '"time":1700000000,"kids":[1,2]}',
          200,
        );
      }),
    );

    final json = await client.fetchItem(42);
    expect(json, isNotNull);
    expect(json!['title'], 'Olá');
  });

  test('fetchItem retorna null quando a API devolve o literal null', () async {
    final client = HnApiClient(
      client: MockClient((request) async => http.Response('null', 200)),
    );

    expect(await client.fetchItem(999999), isNull);
  });

  test('status HTTP diferente de 200 lança HnApiException', () async {
    final client = HnApiClient(
      client: MockClient((request) async => http.Response('', 500)),
    );

    expect(() => client.fetchTopStoryIds(), throwsA(isA<HnApiException>()));
  });
}

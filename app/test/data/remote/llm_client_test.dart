import 'dart:convert';

import 'package:dl_news/data/remote/llm_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _messages = [
  {'role': 'system', 'content': 's'},
  {'role': 'user', 'content': 'u'},
];

http.Response _ok(Object body) => http.Response(jsonEncode(body), 200);

final _openAiOk = _ok({
  'choices': [
    {
      'message': {'content': 'ok'}
    }
  ]
});

void main() {
  Future<String> chat(MockClient mock, {String model = 'm'}) =>
      LlmClient(client: mock).chat(
        baseUrl: 'https://api.commandcode.ai/provider/v1/',
        model: model,
        messages: _messages,
        apiKey: ' secret ',
        jsonMode: true,
      );

  test('400: repete sem os parâmetros opcionais', () async {
    final bodies = <Map<String, dynamic>>[];
    final out = await chat(MockClient((req) async {
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      return bodies.length == 1
          ? http.Response('{"error":{"message":"bad param"}}', 400)
          : _openAiOk;
    }));

    expect(out, 'ok');
    expect(bodies.last.keys, unorderedEquals(['model', 'messages']));
  });

  test('erro leva a mensagem do provedor, sem a chave', () async {
    final mock = MockClient((_) async =>
        http.Response('{"error":{"message":"unsupported model secret"}}', 400));

    await expectLater(
      chat(mock),
      throwsA(isA<LlmException>()
          .having((e) => e.detail, 'detail', 'unsupported model ***')),
    );
  });

  test('Claude no Command Code usa /messages', () async {
    late http.Request sent;
    final out = await chat(MockClient((req) async {
      sent = req;
      return _ok({
        'content': [
          {'type': 'text', 'text': 'ok'}
        ]
      });
    }), model: 'claude-sonnet-5-5');

    expect(out, 'ok');
    expect(sent.url.path, '/provider/v1/messages');
    final body = jsonDecode(sent.body) as Map<String, dynamic>;
    expect(body['system'], 's');
    expect(body['messages'], hasLength(1));
    expect(sent.headers['Authorization'], 'Bearer secret');
  });
}

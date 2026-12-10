import 'dart:convert';

import 'package:dl_news/data/local/llm_notes_repository.dart';
import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/remote/llm_client.dart';
import 'package:dl_news/domain/llm/llm_models.dart';
import 'package:dl_news/domain/llm/llm_prompts.dart';
import 'package:dl_news/domain/llm/llm_service.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _ok(String content) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'content': content}
          },
        ],
      }),
      200,
    );

void main() {
  group('parseScoringResponse', () {
    test('JSON válido com cerca ```json e id desconhecido', () {
      final r = parseScoringResponse('''```json
{"items":[{"id":"a","score":87,"summary":" Resumo "},{"id":"zzz","score":5},{"id":"b","score":250}],"briefing":"Hoje..."}
```''', {'a', 'b'})!;
      expect(r.notes.map((n) => n.id), ['a', 'b']);
      expect(r.notes.first.summary, 'Resumo');
      expect(r.notes.last.score, 100);
      expect(r.briefing, 'Hoje...');
    });

    test('lixo retorna null', () {
      expect(parseScoringResponse('desculpe, não posso', {'a'}), isNull);
      expect(parseScoringResponse('{"items":[{"id":"x","score":1}]}', {'a'}),
          isNull);
    });
  });

  test('buildScoringPrompt corta o resumo e usa os ids', () {
    final m = buildScoringPrompt(
      interests: 'IA',
      items: [
        LlmInputItem(id: 'a', title: 't', source: 's', summary: 'x' * 1000)
      ],
      editionLabel: 'manhã',
    );
    final user = m.last['content']!;
    expect(user, contains('"id":"a"'));
    expect(user.length, lessThan(900));
  });

  test('batches', () {
    expect(batches([1, 2, 3, 4, 5], 2), [
      [1, 2],
      [3, 4],
      [5]
    ]);
  });

  group('LlmClient', () {
    test('envia Bearer e jsonMode; nunca vaza a chave no erro', () async {
      late http.Request seen;
      final c = LlmClient(client: MockClient((req) async {
        seen = req;
        return http.Response('no', 401);
      }));
      await expectLater(
        c.chat(
          baseUrl: 'https://x.test/v1/',
          model: 'm',
          messages: const [],
          apiKey: 'sk-SEGREDO',
          jsonMode: true,
        ),
        throwsA(predicate(
            (e) => e is LlmException && !e.toString().contains('SEGREDO'))),
      );
      expect(seen.url.toString(), 'https://x.test/v1/chat/completions');
      expect(seen.headers['Authorization'], 'Bearer sk-SEGREDO');
      expect(jsonDecode(seen.body)['response_format'], {'type': 'json_object'});
    });

    test('URL inválida', () {
      expect(LlmClient.isValidBaseUrl('ftp://x'), isFalse);
      expect(LlmClient.isValidBaseUrl('http://localhost:11434/v1'), isTrue);
    });
  });

  group('LlmService', () {
    late LocalIndexDatabase db;
    late LlmNotesRepository notes;
    setUp(() async {
      db = await LocalIndexDatabase.openInMemory();
      notes = LlmNotesRepository(db);
    });
    tearDown(() => db.close());

    LlmService svc(MockClientHandler h, {LlmSettings? s}) => LlmService(
          client: LlmClient(client: MockClient(h)),
          settings: () async =>
              s ?? const LlmSettings(enabled: true, privacyAcknowledged: true),
          apiKey: () async => 'k',
          notes: notes,
        );

    test('desligado ou sem aviso aceito: não chama a rede', () async {
      var calls = 0;
      final s = svc((_) async {
        calls++;
        return _ok('x');
      }, s: const LlmSettings(enabled: true));
      expect(await s.isReady(), isFalse);
      expect(
        await s.scoreAndBrief(
          source: SearchSource.rss,
          items: const [LlmInputItem(id: 'a', title: 't', source: 's')],
          editionLabel: 'x',
        ),
        isNull,
      );
      expect(calls, 0);
    });

    test('score: retry após JSON inválido, grava notas', () async {
      var calls = 0;
      final s = svc((_) async {
        calls++;
        return calls == 1
            ? _ok('não é json')
            : _ok(
                '{"items":[{"id":"a","score":70,"summary":"ok"}],"briefing":"B"}');
      });
      final r = await s.scoreAndBrief(
        source: SearchSource.rss,
        items: const [LlmInputItem(id: 'a', title: 't', source: 's')],
        editionLabel: 'manhã',
      );
      expect(calls, 2);
      expect(r!.briefing, 'B');
      expect((await notes.scores(SearchSource.rss))['a'], 70);
    });

    test('summarizeArticle grava e briefings persistem', () async {
      final s = svc((_) async => _ok('- ponto 1'));
      expect(
        await s.summarizeArticle(
            source: SearchSource.rss, itemId: 'a', title: 't', text: 'texto'),
        '- ponto 1',
      );
      expect((await notes.note(SearchSource.rss, 'a'))!.summary, '- ponto 1');
      await notes.saveBriefing(Briefing(
          id: 0, kind: 'daily', editionAt: DateTime(2026, 12, 9), text: 'D'));
      expect((await notes.latestBriefing())!.text, 'D');
    });
  });
}

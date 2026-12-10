import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:stream_channel/stream_channel.dart' show StreamChannelMixin;
import 'package:dl_news/sync/nostr/relay_pool.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Dublê de [WebSocketSink] — só coleta o que foi enviado, ignorando
/// `closeCode`/`closeReason` (não fazem sentido fora de um WebSocket real).
class _FakeWebSocketSink implements WebSocketSink {
  _FakeWebSocketSink(this._outgoing);

  final StreamController<dynamic> _outgoing;

  @override
  void add(dynamic event) => _outgoing.add(event);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _outgoing.addError(error, stackTrace);

  @override
  Future addStream(Stream stream) => _outgoing.addStream(stream);

  @override
  Future close([int? closeCode, String? closeReason]) => _outgoing.close();

  @override
  Future get done => _outgoing.done;
}

/// Dublê de [WebSocketChannel] sobre dois `StreamController`s planos (um
/// para o que o "relay" manda, outro para o que o [RelayPool] publica) —
/// deixa testar o parsing/dedupe de frames sem WebSocket real (SPEC §16
/// pede cobertura de sync sem depender de rede/relay externo).
class FakeWebSocketChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  FakeWebSocketChannel({
    required StreamController<dynamic> incoming,
    required StreamController<dynamic> outgoing,
  })  : stream = incoming.stream,
        sink = _FakeWebSocketSink(outgoing);

  @override
  final Stream stream;

  @override
  final WebSocketSink sink;

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  Future<void> get ready => Future.value();
}

void main() {
  late StreamController<dynamic> incoming;
  late StreamController<dynamic> outgoing;
  late RelayPool pool;

  setUp(() async {
    incoming = StreamController<dynamic>.broadcast();
    outgoing = StreamController<dynamic>.broadcast();
    pool = RelayPool(
      ['wss://fake.relay.test'],
      channelFactory: (_) =>
          FakeWebSocketChannel(incoming: incoming, outgoing: outgoing),
    );
    await pool.connect();
  });

  tearDown(() async {
    await pool.close();
    await outgoing.close();
  });

  /// Simula o relay mandando um frame cru, como faria por WebSocket.
  void relaySends(Object frame) => incoming.add(jsonEncode(frame));

  test('EVENT chega em events()', () async {
    final future = pool.events.first;
    relaySends([
      'EVENT',
      'sub-1',
      {'id': 'abc', 'content': 'cifrado'},
    ]);

    final event = await future;
    expect(event['id'], 'abc');
  });

  test('EVENT repetido (mesmo id) não duplica em events()', () async {
    final received = <Map<String, Object?>>[];
    final sub = pool.events.listen(received.add);

    relaySends([
      'EVENT',
      'sub-1',
      {'id': 'dup', 'content': 'x'},
    ]);
    relaySends([
      'EVENT',
      'sub-1',
      {'id': 'dup', 'content': 'x'},
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();

    expect(received, hasLength(1));
  });

  test('frame JSON malformado não derruba o pool nem propaga erro', () async {
    final received = <Map<String, Object?>>[];
    final errors = <Object>[];
    final sub = pool.events.listen(received.add, onError: errors.add);

    incoming.add('isto não é JSON válido {{{');
    relaySends([
      'EVENT',
      'sub-1',
      {'id': 'depois-do-lixo', 'content': 'x'},
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();

    expect(errors, isEmpty);
    expect(received.map((e) => e['id']), ['depois-do-lixo']);
  });

  test('NOTICE é ignorado sem erro e não aparece em events()', () async {
    final received = <Map<String, Object?>>[];
    final errors = <Object>[];
    final sub = pool.events.listen(received.add, onError: errors.add);

    relaySends(['NOTICE', 'mensagem do relay']);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();

    expect(errors, isEmpty);
    expect(received, isEmpty);
  });

  test('OK emite em okNotices, não em events()', () async {
    final received = <Map<String, Object?>>[];
    final oks = <RelayOk>[];
    final sub = pool.events.listen(received.add);
    final okSub = pool.okNotices.listen(oks.add);

    relaySends(['OK', 'event-id', true, '']);
    relaySends(['OK', 'event-id-2', false, 'rate-limited: slow down']);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();
    await okSub.cancel();

    expect(received, isEmpty);
    expect(oks, hasLength(2));
    expect(oks[0].eventId, 'event-id');
    expect(oks[0].accepted, isTrue);
    expect(oks[1].eventId, 'event-id-2');
    expect(oks[1].accepted, isFalse);
    expect(oks[1].message, 'rate-limited: slow down');
  });

  test('EOSE emite o subscriptionId em eoseNotices, não em events()', () async {
    final received = <Map<String, Object?>>[];
    final eoseIds = <String>[];
    final sub = pool.events.listen(received.add);
    final eoseSub = pool.eoseNotices.listen(eoseIds.add);

    relaySends(['EOSE', 'sub-1']);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();
    await eoseSub.cancel();

    expect(received, isEmpty);
    expect(eoseIds, ['sub-1']);
  });

  test('publish() envia o evento assinado pelo sink do relay', () async {
    final sentFrames = <dynamic>[];
    final sub = outgoing.stream.listen(sentFrames.add);

    pool.publish({'id': 'evt-1', 'sig': 'fake-sig', 'content': 'cifrado'});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();

    expect(sentFrames, hasLength(1));
    final frame = jsonDecode(sentFrames.single as String) as List<dynamic>;
    expect(frame[0], 'EVENT');
    expect((frame[1] as Map)['id'], 'evt-1');
  });

  group('reconexão', () {
    // Cada geração simula uma conexão TCP/WebSocket distinta ao mesmo relay
    // — diferente do `incoming`/`outgoing` únicos do resto do arquivo, aqui
    // precisamos de controllers próprios por tentativa para provar que uma
    // conexão nova não herda nada da anterior (é exatamente isso que testa
    // a armadilha documentada em knowledge/concepts/testing.md: bugs de
    // ciclo de vida de conexão escapam de um fake único e persistente).
    late List<_Generation> generations;
    late RelayPool reconnectingPool;

    setUp(() {
      generations = [];
    });

    tearDown(() async {
      await reconnectingPool.close();
    });

    RelayPool buildPool({
      Duration Function(int attempt)? backoffFor,
      bool resolveReady = true,
    }) {
      reconnectingPool = RelayPool(
        ['wss://fake.relay.test'],
        channelFactory: (_) {
          final gen = _Generation(resolveReady: resolveReady);
          generations.add(gen);
          return gen.channel;
        },
        backoffFor: backoffFor ?? (_) => const Duration(milliseconds: 5),
      );
      return reconnectingPool;
    }

    test('reconecta com backoff depois que o canal cai', () async {
      final pool = buildPool();
      await pool.connect();
      expect(generations, hasLength(1));

      await generations[0].incoming.close();
      // Ainda dentro do backoff (5ms): não reconectou de imediato.
      expect(generations, hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(generations, hasLength(2));
    });

    test(
      'reconexão reenvia subscrições ativas só para o canal novo',
      () async {
        final pool = buildPool();
        await pool.connect();
        pool.subscribe('chat-inbox', [
          {
            'kinds': [1059],
          },
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        // O REQ inicial foi só para a 1ª geração.
        expect(generations[0].sent, hasLength(1));

        await generations[0].incoming.close();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(generations, hasLength(2));

        // A 2ª geração recebeu o replay do REQ sem precisar de um novo
        // subscribe() explícito — o relay não lembra subscrições da conexão
        // anterior, então sem isso a reconexão seria "muda".
        expect(generations[1].sent, hasLength(1));
        final frame = jsonDecode(generations[1].sent.single as String) as List;
        expect(frame, [
          'REQ',
          'chat-inbox',
          {
            'kinds': [1059]
          }
        ]);
      },
    );

    test(
      'evento entregue à conexão nova depois de reconectar ainda chega em events()',
      () async {
        final pool = buildPool();
        await pool.connect();

        await generations[0].incoming.close();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(generations, hasLength(2));

        final future = pool.events.first;
        generations[1].incoming.add(
              jsonEncode([
                'EVENT',
                'sub-1',
                {'id': 'depois-de-reconectar'},
              ]),
            );
        final event = await future;
        expect(event['id'], 'depois-de-reconectar');
      },
    );

    test('close() não agenda reconexão mesmo se o canal cair depois', () async {
      final pool = buildPool();
      await pool.connect();
      expect(generations, hasLength(1));

      await pool.close();
      // `close()` só fecha o lado de saída (sink) — o `incoming` do fake
      // simula o relay derrubando a conexão dele por conta própria, o que
      // dispararia `onDone` normalmente. Isso não deve agendar reconexão
      // porque o fechamento foi intencional (`_closed`).
      await generations[0].incoming.close();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(generations, hasLength(1));
    });

    test(
      'tentativas sucessivas sem sucesso aumentam o número da tentativa',
      () async {
        // `ready` nunca resolve aqui de propósito: se resolvesse (como no
        // resto do arquivo), o pool trataria a próxima queda como uma
        // primeira tentativa nova em vez de continuar a escalada — o que é
        // o comportamento certo quando a reconexão de fato vingou, mas
        // esconderia a escalada se usado neste teste.
        final delays = <int>[];
        final pool = buildPool(
          resolveReady: false,
          backoffFor: (attempt) {
            delays.add(attempt);
            return const Duration(milliseconds: 5);
          },
        );
        await pool.connect();

        await generations[0].incoming.close();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(generations, hasLength(2));

        await generations[1].incoming.close();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(generations, hasLength(3));

        expect(delays, [1, 2]);
      },
    );
  });
}

/// Uma "geração" de conexão fake para os testes de reconexão: controllers
/// próprios (não compartilhados entre tentativas), para que fechar `incoming`
/// simule fielmente uma conexão caindo sem vazar estado para a próxima.
class _Generation {
  _Generation({bool resolveReady = true})
      : incoming = StreamController<dynamic>(),
        outgoing = StreamController<dynamic>() {
    channel = resolveReady
        ? FakeWebSocketChannel(incoming: incoming, outgoing: outgoing)
        : _NeverReadyFakeWebSocketChannel(
            incoming: incoming,
            outgoing: outgoing,
          );
    outgoing.stream.listen(sent.add);
  }

  final StreamController<dynamic> incoming;
  final StreamController<dynamic> outgoing;
  final sent = <dynamic>[];
  late final FakeWebSocketChannel channel;
}

/// Variante que nunca completa [ready] — simula um relay que nunca chega a
/// terminar o handshake, para testar a escalada do backoff sem o reset
/// automático que uma reconexão bem-sucedida dispara.
class _NeverReadyFakeWebSocketChannel extends FakeWebSocketChannel {
  _NeverReadyFakeWebSocketChannel({
    required super.incoming,
    required super.outgoing,
  });

  @override
  Future<void> get ready => Completer<void>().future;
}

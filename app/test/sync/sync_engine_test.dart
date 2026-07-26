import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:stream_channel/stream_channel.dart' show StreamChannelMixin;
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/sync/nostr/kinds.dart';
import 'package:dl_news/sync/nostr/relay_pool.dart';
import 'package:dl_news/sync/sync_engine.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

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
  late RelayPool relayPool;
  late AppDatabase database;
  late SyncEngine engine;
  late nostr.Keys ownKeys;

  setUp(() async {
    incoming = StreamController<dynamic>.broadcast();
    outgoing = StreamController<dynamic>.broadcast();
    relayPool = RelayPool(
      ['wss://fake.relay.test'],
      channelFactory: (_) =>
          FakeWebSocketChannel(incoming: incoming, outgoing: outgoing),
    );
    await relayPool.connect();
    database = await AppDatabase.openInMemory();
    engine = SyncEngine(database: database, relayPool: relayPool);
    ownKeys = nostr.Keys.generate();
  });

  tearDown(() async {
    await database.close();
    await relayPool.close();
    await outgoing.close();
  });

  /// Simula um evento chegando de um relay real, como faria por WebSocket.
  void relaySends(Object frame) => incoming.add(jsonEncode(frame));

  test(
    'push publica um evento assinado e cifrado com o próprio kind',
    () async {
      await database.crdt.execute(
        "INSERT INTO story_user_state (id, read, favorite) VALUES ('42', 1, 0)",
      );

      final sentFrames = <dynamic>[];
      final sub = outgoing.stream.listen(sentFrames.add);

      await engine.push(
        secretKeyHex: ownKeys.secret,
        publicKeyHex: ownKeys.public,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();

      expect(sentFrames, hasLength(1));
      final frame = jsonDecode(sentFrames.single as String) as List<dynamic>;
      expect(frame[0], 'EVENT');
      final event = frame[1] as Map<String, dynamic>;
      expect(event['kind'], templateChangesetKind);
      expect(event['pubkey'], ownKeys.public);
      // O conteúdo nunca aparece em texto plano no evento publicado.
      expect(event['content'], isNot(contains('story_user_state')));
      expect(nostr.Event.fromMap(event).isValid(), isTrue);
    },
  );

  test(
    'push sem novas mudanças desde o último não republica (watermark)',
    () async {
      await database.crdt.execute(
        "INSERT INTO story_user_state (id, read, favorite) VALUES ('42', 1, 0)",
      );

      final sentFrames = <dynamic>[];
      final sub = outgoing.stream.listen(sentFrames.add);

      // 1º push: publica o estado local.
      await engine.push(
        secretKeyHex: ownKeys.secret,
        publicKeyHex: ownKeys.public,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sentFrames, hasLength(1));

      // 2º push sem nenhuma mutação local nova: o watermark suprime — nada é
      // republicado (antes do watermark, republicaria o estado inteiro).
      await engine.push(
        secretKeyHex: ownKeys.secret,
        publicKeyHex: ownKeys.public,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sentFrames, hasLength(1),
          reason: 'push sem delta não deve publicar nada');

      // Uma nova mutação local → o próximo push volta a publicar (o delta).
      await database.crdt.execute(
        "INSERT INTO story_user_state (id, read, favorite) VALUES ('43', 0, 1)",
      );
      await engine.push(
        secretKeyHex: ownKeys.secret,
        publicKeyHex: ownKeys.public,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();
      expect(sentFrames, hasLength(2));
    },
  );

  test(
    'pull decifra e aplica um changeset publicado por outro dispositivo',
    () async {
      // "Outro dispositivo": banco e pool de relay próprios (dublê de
      // WebSocket separado), só para produzir um evento de changeset
      // realista — assinado e cifrado — sem tocar no pool que `engine` usa.
      final remoteIncoming = StreamController<dynamic>.broadcast();
      final remoteOutgoing = StreamController<dynamic>.broadcast();
      final remoteRelayPool = RelayPool(
        ['wss://fake.relay.test'],
        channelFactory: (_) => FakeWebSocketChannel(
          incoming: remoteIncoming,
          outgoing: remoteOutgoing,
        ),
      );
      await remoteRelayPool.connect();
      final remoteDatabase = await AppDatabase.openInMemory();
      await remoteDatabase.crdt.execute(
        "INSERT INTO story_user_state (id, read, favorite) VALUES ('99', 0, 1)",
      );
      final remoteEngine = SyncEngine(
        database: remoteDatabase,
        relayPool: remoteRelayPool,
      );

      final sentFrames = <dynamic>[];
      final sub = remoteOutgoing.stream.listen(sentFrames.add);
      await remoteEngine.push(
        secretKeyHex: ownKeys.secret,
        publicKeyHex: ownKeys.public,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();
      final publishedEvent = (jsonDecode(sentFrames.single as String)
          as List)[1] as Map<String, dynamic>;

      await remoteDatabase.close();
      await remoteRelayPool.close();
      await remoteOutgoing.close();
      await remoteIncoming.close();

      final pullFuture = engine.pull(
        secretKeyHex: ownKeys.secret,
        publicKeyHex: ownKeys.public,
      );
      // Dá tempo do REQ do snapshot chegar antes de responder.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      relaySends(['EOSE', 'bootstrap-snapshot']); // sem snapshot
      await Future<void>.delayed(const Duration(milliseconds: 10));
      relaySends(['EVENT', 'bootstrap-changesets', publishedEvent]);
      relaySends(['EOSE', 'bootstrap-changesets']);

      await pullFuture;

      final localRows = await database.crdt.query(
        'SELECT * FROM story_user_state',
      );
      expect(localRows, hasLength(1));
      expect(localRows.single['id'], '99');
      expect(localRows.single['favorite'], 1);
    },
  );
}

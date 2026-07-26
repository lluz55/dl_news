import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:stream_channel/stream_channel.dart' show StreamChannelMixin;
import 'package:dl_news/data/local/hidden/chat_local_repository.dart';
import 'package:dl_news/data/local/hidden/hidden_database.dart';
import 'package:dl_news/sync/chat_sync_engine.dart';
import 'package:dl_news/sync/nostr/kinds.dart';
import 'package:dl_news/sync/nostr/relay_pool.dart';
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
  late Directory tempDir;

  setUp(() {
    incoming = StreamController<dynamic>.broadcast();
    outgoing = StreamController<dynamic>.broadcast();
    tempDir = Directory.systemTemp.createTempSync('chat_sync_engine_test');
  });

  tearDown(() async {
    await outgoing.close();
    tempDir.deleteSync(recursive: true);
  });

  void relaySends(Object frame) => incoming.add(jsonEncode(frame));

  test('sendMessage publica um gift wrap endereçado ao destinatário', () async {
    final relayPool = RelayPool(
      ['wss://fake.relay.test'],
      channelFactory: (_) =>
          FakeWebSocketChannel(incoming: incoming, outgoing: outgoing),
    );
    await relayPool.connect();
    final database = await HiddenDatabase.setup(
      cipherKey: const [1, 2, 3],
      path: '${tempDir.path}/alice.sqlite',
    );
    final alice = nostr.Keys.generate();
    final bob = nostr.Keys.generate();
    final repository = ChatLocalRepository(database, ownPubkey: alice.public);
    final engine = ChatSyncEngine(relayPool: relayPool, repository: repository);

    final sentFrames = <dynamic>[];
    final sub = outgoing.stream.listen(sentFrames.add);

    await engine.sendMessage(
      peerPubkey: bob.public,
      body: 'oi Bob',
      ownSecretKey: alice.secret,
      ownPublicKey: alice.public,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();

    expect(sentFrames, hasLength(1));
    final frame = jsonDecode(sentFrames.single as String) as List<dynamic>;
    final event = frame[1] as Map<String, dynamic>;
    expect(event['kind'], nip17GiftWrapKind);
    expect(
      (event['tags'] as List).any((t) => t[0] == 'p' && t[1] == bob.public),
      isTrue,
    );

    // A mensagem também já fica salva localmente (otimista).
    final threadId = await repository.ensureThreadWith(bob.public);
    final messages = await repository.watchMessages(threadId).first;
    expect(messages.single.body, 'oi Bob');

    await database.close();
    await relayPool.close();
  });

  test('watchIncoming decifra e salva na thread certa', () async {
    final alice = nostr.Keys.generate();
    final bob = nostr.Keys.generate();

    // Alice publica (dublê de WebSocket próprio, só para produzir um
    // gift wrap realista, sem tocar no pool que Bob usa para receber).
    final aliceOutgoing = StreamController<dynamic>.broadcast();
    final aliceIncoming = StreamController<dynamic>.broadcast();
    final aliceRelayPool = RelayPool(
      ['wss://fake.relay.test'],
      channelFactory: (_) => FakeWebSocketChannel(
        incoming: aliceIncoming,
        outgoing: aliceOutgoing,
      ),
    );
    await aliceRelayPool.connect();
    final aliceDb = await HiddenDatabase.setup(
      cipherKey: const [1, 2, 3],
      path: '${tempDir.path}/alice.sqlite',
    );
    final aliceEngine = ChatSyncEngine(
      relayPool: aliceRelayPool,
      repository: ChatLocalRepository(aliceDb, ownPubkey: alice.public),
    );

    final sentFrames = <dynamic>[];
    final sub = aliceOutgoing.stream.listen(sentFrames.add);
    await aliceEngine.sendMessage(
      peerPubkey: bob.public,
      body: 'oi Bob, aqui é a Alice',
      ownSecretKey: alice.secret,
      ownPublicKey: alice.public,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();
    final giftWrapEvent = (jsonDecode(sentFrames.single as String) as List)[1]
        as Map<String, dynamic>;

    await aliceDb.close();
    await aliceRelayPool.close();
    await aliceOutgoing.close();
    await aliceIncoming.close();

    // Bob recebe pelo pool "real" deste teste.
    final bobRelayPool = RelayPool(
      ['wss://fake.relay.test'],
      channelFactory: (_) =>
          FakeWebSocketChannel(incoming: incoming, outgoing: outgoing),
    );
    await bobRelayPool.connect();
    final bobDb = await HiddenDatabase.setup(
      cipherKey: const [4, 5, 6],
      path: '${tempDir.path}/bob.sqlite',
    );
    final bobRepository = ChatLocalRepository(bobDb, ownPubkey: bob.public);
    final bobEngine = ChatSyncEngine(
      relayPool: bobRelayPool,
      repository: bobRepository,
    );

    final incomingDone = bobEngine
        .watchIncoming(ownSecretKey: bob.secret, ownPublicKey: bob.public)
        .first;

    await Future<void>.delayed(const Duration(milliseconds: 10));
    relaySends(['EVENT', 'chat-inbox', giftWrapEvent]);
    await incomingDone;

    final threadId = await bobRepository.ensureThreadWith(alice.public);
    final messages = await bobRepository.watchMessages(threadId).first;
    expect(messages.single.body, 'oi Bob, aqui é a Alice');
    expect(messages.single.senderPubkey, alice.public);

    await bobDb.close();
    await bobRelayPool.close();
  });
}

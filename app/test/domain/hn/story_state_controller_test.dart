import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:stream_channel/stream_channel.dart' show StreamChannelMixin;
import 'package:dl_news/crypto/key_manager.dart';
import 'package:dl_news/crypto/providers.dart';
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/domain/hn/story_state_controller.dart';
import 'package:dl_news/sync/nostr/kinds.dart';
import 'package:dl_news/sync/nostr/relay_pool.dart';
import 'package:dl_news/sync/providers.dart';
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

class _FakeWebSocketChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  _FakeWebSocketChannel({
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

class _FixedKeyManager extends KeyManager {
  _FixedKeyManager(this._keys);
  final nostr.Keys _keys;

  @override
  Future<nostr.Keys> loadOrCreate() async => _keys;
}

/// Sem chave local (Web): `loadOrCreate` lança, e o controller deve engolir
/// a falha de publicação sem afetar o write local.
class _WebKeyManager extends KeyManager {
  @override
  Future<nostr.Keys> loadOrCreate() async => throw UnsupportedError('web');
}

void main() {
  late StreamController<dynamic> incoming;
  late StreamController<dynamic> outgoing;
  late RelayPool relayPool;
  late AppDatabase database;
  late nostr.Keys ownKeys;

  setUp(() async {
    incoming = StreamController<dynamic>.broadcast();
    outgoing = StreamController<dynamic>.broadcast();
    relayPool = RelayPool(
      ['wss://fake.relay.test'],
      channelFactory: (_) =>
          _FakeWebSocketChannel(incoming: incoming, outgoing: outgoing),
    );
    await relayPool.connect();
    database = await AppDatabase.openInMemory();
    ownKeys = nostr.Keys.generate();
  });

  tearDown(() async {
    await database.close();
    await relayPool.close();
    await outgoing.close();
    await incoming.close();
  });

  /// A publicação é fire-and-forget e a cifra NIP-44 roda num isolate de
  /// fundo (`compute`) — a latência varia (cold start do isolate pode passar
  /// de 50ms), então esperar por um tempo fixo é instável. Espera a condição
  /// (o frame chegar) com um teto generoso.
  Future<void> waitForFrames(List<dynamic> frames, {int expected = 1}) async {
    for (var i = 0; i < 200 && frames.length < expected; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  ProviderContainer containerWith(KeyManager keyManager) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        keyManagerProvider.overrideWithValue(keyManager),
        relayPoolProvider.overrideWith((ref) async => relayPool),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
      'markRead persiste no store local e publica o changeset para os '
      'outros dispositivos do dono', () async {
    final container = containerWith(_FixedKeyManager(ownKeys));

    final sentFrames = <dynamic>[];
    final sub = outgoing.stream.listen(sentFrames.add);

    await container.read(storyStateControllerProvider).markRead('42');

    // Write local visível de imediato (otimista), antes de qualquer relay.
    final rows = await database.crdt.query(
      'SELECT id, read FROM story_user_state WHERE id = ?',
      ['42'],
    );
    expect(rows.single['read'], 1);

    // A publicação é fire-and-forget: espera o push assíncrono correr.
    await waitForFrames(sentFrames);
    await sub.cancel();

    expect(sentFrames, hasLength(1));
    final frame = jsonDecode(sentFrames.single as String) as List<dynamic>;
    expect(frame[0], 'EVENT');
    final event = frame[1] as Map<String, dynamic>;
    expect(event['kind'], templateChangesetKind);
    expect(event['pubkey'], ownKeys.public);
    // Auto-cifra: par NIP-44 é a própria pubkey (mesmo dono), nunca texto
    // plano no evento.
    expect(event['content'], isNot(contains('story_user_state')));
  });

  test('setFavorite marca o favorito localmente e também publica', () async {
    final container = containerWith(_FixedKeyManager(ownKeys));

    final sentFrames = <dynamic>[];
    final sub = outgoing.stream.listen(sentFrames.add);

    await container
        .read(storyStateControllerProvider)
        .setFavorite('7', favorite: true);

    final rows = await database.crdt.query(
      'SELECT id, favorite FROM story_user_state WHERE id = ?',
      ['7'],
    );
    expect(rows.single['favorite'], 1);

    await waitForFrames(sentFrames);
    await sub.cancel();
    expect(sentFrames, hasLength(1));
  });

  test(
      'falha na publicação (sem chave local / offline) não afeta o write '
      'local — sync é best-effort', () async {
    final container = containerWith(_WebKeyManager());

    // Não deve lançar mesmo que a publicação seja impossível.
    await container.read(storyStateControllerProvider).markRead('99');

    final rows = await database.crdt.query(
      'SELECT id, read FROM story_user_state WHERE id = ?',
      ['99'],
    );
    expect(rows.single['read'], 1);

    // Nada foi publicado (sem identidade local não há como cifrar/assinar).
    final sentFrames = <dynamic>[];
    final sub = outgoing.stream.listen(sentFrames.add);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();
    expect(sentFrames, isEmpty);
  });
}

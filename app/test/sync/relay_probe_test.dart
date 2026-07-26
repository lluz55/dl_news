import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stream_channel/stream_channel.dart' show StreamChannelMixin;
import 'package:dl_news/sync/nostr/relay_probe.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Dublê mínimo — só precisa responder ao `ready` (síncrono ou com erro);
/// nada mais do canal importa para `RelayProbe.testConnection`.
class _FakeChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  _FakeChannel({Object? readyError})
      : ready = readyError == null ? Future.value() : Future.error(readyError);

  @override
  final Future<void> ready;

  @override
  Stream get stream => const Stream.empty();

  @override
  WebSocketSink get sink => _FakeSink();

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;
}

class _FakeSink implements WebSocketSink {
  @override
  void add(dynamic event) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future addStream(Stream stream) async {}

  @override
  Future close([int? closeCode, String? closeReason]) async {}

  @override
  Future get done => Future.value();
}

void main() {
  group('testConnection', () {
    test('canal pronto sem erro -> ok com latência medida', () async {
      final probe = RelayProbe(channelFactory: (_) => _FakeChannel());
      final result = await probe.testConnection('wss://fake.relay.test');

      expect(result.status, RelayProbeStatus.ok);
      expect(result.latency, isNotNull);
      expect(result.errorMessage, isNull);
    });

    test('canal que falha ao abrir -> error com mensagem', () async {
      final probe = RelayProbe(
        channelFactory: (_) => _FakeChannel(readyError: 'boom'),
      );
      final result = await probe.testConnection('wss://fake.relay.test');

      expect(result.status, RelayProbeStatus.error);
      expect(result.errorMessage, contains('boom'));
    });
  });

  group('fetchInfo', () {
    test('resposta 200 válida -> RelayInfo com os campos NIP-11', () async {
      final probe = RelayProbe(
        httpGet: (uri, headers) async => http.Response(
          '{"name":"Test Relay","description":"desc","software":"strfry",'
          '"version":"1.0","supported_nips":[1,11,44]}',
          200,
        ),
      );

      final info = await probe.fetchInfo('wss://fake.relay.test');

      expect(info, isNotNull);
      expect(info!.name, 'Test Relay');
      expect(info.description, 'desc');
      expect(info.software, 'strfry');
      expect(info.version, '1.0');
      expect(info.supportedNips, [1, 11, 44]);
    });

    test('status diferente de 200 -> null', () async {
      final probe = RelayProbe(
        httpGet: (uri, headers) async => http.Response('not found', 404),
      );

      expect(await probe.fetchInfo('wss://fake.relay.test'), isNull);
    });

    test('erro de rede -> null, nunca propaga', () async {
      final probe = RelayProbe(
        httpGet: (uri, headers) => Future.error(Exception('sem rede')),
      );

      expect(await probe.fetchInfo('wss://fake.relay.test'), isNull);
    });

    test('converte wss:// para https:// ao montar a URL do NIP-11', () async {
      Uri? requestedUri;
      final probe = RelayProbe(
        httpGet: (uri, headers) async {
          requestedUri = uri;
          return http.Response('{}', 200);
        },
      );

      await probe.fetchInfo('wss://relay.example.org/path');

      expect(requestedUri!.scheme, 'https');
      expect(requestedUri!.host, 'relay.example.org');
    });
  });
}

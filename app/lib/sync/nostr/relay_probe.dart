import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

/// Resultado de um teste de conectividade (SPEC §7.3) — nunca lançado como
/// exceção, sempre um valor: a `RelaysScreen` só precisa decidir o que
/// mostrar, não tratar erro de rede como caso excepcional.
enum RelayProbeStatus { checking, ok, error }

class RelayProbeResult {
  const RelayProbeResult.ok(Duration latency)
      : this._(status: RelayProbeStatus.ok, latency: latency);

  const RelayProbeResult.error(String message)
      : this._(status: RelayProbeStatus.error, errorMessage: message);

  static const checking = RelayProbeResult._(status: RelayProbeStatus.checking);

  const RelayProbeResult._({
    required this.status,
    this.latency,
    this.errorMessage,
  });

  final RelayProbeStatus status;
  final Duration? latency;
  final String? errorMessage;
}

/// Metadados NIP-11 do relay (opcionais — nem todo relay implementa) —
/// puramente informativo, nunca persistido (SPEC §7.3: só a URL é
/// configuração de domínio).
class RelayInfo {
  const RelayInfo({
    this.name,
    this.description,
    this.software,
    this.version,
    this.supportedNips = const [],
  });

  final String? name;
  final String? description;
  final String? software;
  final String? version;
  final List<int> supportedNips;
}

/// Testa conectividade e busca informações NIP-11 de um relay — serviço
/// isolado do [RelayPool] de propósito: aqui a conexão é efêmera (um teste
/// pontual, fechada logo em seguida), o pool é para a conexão de verdade,
/// de longa duração.
class RelayProbe {
  RelayProbe({
    WebSocketChannel Function(Uri)? channelFactory,
    Future<http.Response> Function(Uri uri, Map<String, String> headers)?
        httpGet,
  })  : _channelFactory = channelFactory ?? WebSocketChannel.connect,
        _httpGet =
            httpGet ?? ((uri, headers) => http.get(uri, headers: headers));

  final WebSocketChannel Function(Uri) _channelFactory;
  final Future<http.Response> Function(Uri uri, Map<String, String> headers)
      _httpGet;

  /// Abre e fecha uma conexão WebSocket só para medir se o relay responde
  /// — não assina nem publica nada.
  Future<RelayProbeResult> testConnection(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final stopwatch = Stopwatch()..start();
    WebSocketChannel? channel;
    try {
      channel = _channelFactory(Uri.parse(url));
      await channel.ready.timeout(timeout);
      stopwatch.stop();
      return RelayProbeResult.ok(stopwatch.elapsed);
    } on Object catch (error) {
      return RelayProbeResult.error(error.toString());
    } finally {
      unawaited(channel?.sink.close());
    }
  }

  /// GET NIP-11 (`Accept: application/nostr+json`) na origem HTTP(S)
  /// equivalente da URL do relay. `null` em qualquer falha (relay pode não
  /// implementar NIP-11) — quem chama mostra "informação indisponível",
  /// nunca um erro.
  Future<RelayInfo?> fetchInfo(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final wsUri = Uri.parse(url);
      final httpUri = wsUri.replace(
        scheme: wsUri.scheme == 'wss' ? 'https' : 'http',
      );
      final response = await _httpGet(httpUri, const {
        'Accept': 'application/nostr+json',
      }).timeout(timeout);
      if (response.statusCode != 200) return null;

      final json = jsonDecode(response.body) as Map<String, Object?>;
      return RelayInfo(
        name: json['name'] as String?,
        description: json['description'] as String?,
        software: json['software'] as String?,
        version: json['version'] as String?,
        supportedNips: (json['supported_nips'] as List<dynamic>?)
                ?.map((nip) => (nip as num).toInt())
                .toList(growable: false) ??
            const [],
      );
    } on Object {
      return null;
    }
  }
}

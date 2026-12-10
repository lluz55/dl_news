import 'dart:convert';

import 'package:http/http.dart' as http;

class LlmException implements Exception {
  const LlmException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'LlmException(${statusCode ?? '-'}): $message';
}

/// Cliente mínimo para APIs **compatíveis com OpenAI**
/// (`POST {baseUrl}/chat/completions`) — OpenAI, OpenRouter, Groq, Ollama,
/// LM Studio… Sem SDK, sem streaming (v1). A chave de API só trafega no
/// header `Authorization` e **nunca** aparece em mensagens de erro/log.
class LlmClient {
  LlmClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const timeout = Duration(seconds: 90);

  /// `true` se [baseUrl] é http(s) válido.
  static bool isValidBaseUrl(String baseUrl) {
    final u = Uri.tryParse(baseUrl.trim());
    return u != null &&
        (u.scheme == 'http' || u.scheme == 'https') &&
        u.host.isNotEmpty;
  }

  /// Envia [messages] (`[{role, content}]`) e devolve o texto da resposta.
  Future<String> chat({
    required String baseUrl,
    required String model,
    required List<Map<String, String>> messages,
    String? apiKey,
    bool jsonMode = false,
    double temperature = 0.2,
  }) async {
    if (!isValidBaseUrl(baseUrl)) throw const LlmException('URL base inválida');
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('$base/chat/completions'),
            headers: {
              'Content-Type': 'application/json',
              if (apiKey != null && apiKey.isNotEmpty)
                'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({
              'model': model,
              'messages': messages,
              'temperature': temperature,
              if (jsonMode) 'response_format': {'type': 'json_object'},
            }),
          )
          .timeout(timeout);
    } on Exception catch (e) {
      // Não inclui `e.toString()` cru: algumas libs ecoam headers/URL.
      throw LlmException('falha de rede (${e.runtimeType})');
    }
    if (res.statusCode != 200) {
      throw LlmException('HTTP ${res.statusCode}', statusCode: res.statusCode);
    }
    try {
      final body =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final content = (body['choices'] as List).first['message']['content'];
      if (content is! String || content.trim().isEmpty) {
        throw const FormatException('vazio');
      }
      return content;
    } on Object {
      throw const LlmException('resposta inesperada do servidor');
    }
  }

  void close() => _client.close();
}

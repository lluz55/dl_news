import 'dart:convert';

import 'package:http/http.dart' as http;

class LlmException implements Exception {
  const LlmException(this.message, {this.statusCode, this.detail});

  final String message;
  final int? statusCode;

  /// Mensagem devolvida pelo provedor (sem a chave de API).
  final String? detail;

  @override
  String toString() => 'LlmException(${statusCode ?? '-'}): $message'
      '${detail == null ? '' : ' — $detail'}';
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
  ///
  /// Provedores "compatíveis" divergem: alguns recusam `temperature`/
  /// `response_format` (400) e alguns modelos (Claude no Command Code) só
  /// existem em `/messages` (formato Anthropic). Os dois casos são tentados
  /// de novo automaticamente.
  Future<String> chat({
    required String baseUrl,
    required String model,
    required List<Map<String, String>> messages,
    String? apiKey,
    bool jsonMode = false,
    double temperature = 0.2,
  }) async {
    final base = _base(baseUrl);
    final key = apiKey?.trim();
    if (model.startsWith('claude') &&
        Uri.parse(base).host.endsWith('commandcode.ai')) {
      return _anthropic(base, model, messages, key);
    }
    final full = <String, Object?>{
      'model': model,
      'messages': messages,
      'temperature': temperature,
      if (jsonMode) 'response_format': {'type': 'json_object'},
    };
    try {
      return await _openAi(base, full, key);
    } on LlmException catch (e) {
      if (e.statusCode != 400) rethrow;
      if (e.detail?.contains('/messages') ?? false) {
        return _anthropic(base, model, messages, key);
      }
      // Só o essencial; se falhar de novo, o erro sobe com o detalhe.
      return _openAi(base, {'model': model, 'messages': messages}, key);
    }
  }

  /// Ids dos modelos publicados em `GET {baseUrl}/models`.
  Future<List<String>> listModels({
    required String baseUrl,
    String? apiKey,
  }) async {
    final base = _base(baseUrl);
    final key = apiKey?.trim();
    final body = await _send(
      () => _client.get(Uri.parse('$base/models'), headers: _headers(key)),
      key,
    );
    try {
      return [
        for (final m in body['data'] as List) (m as Map)['id'] as String,
      ]..sort();
    } on Object {
      throw const LlmException('resposta inesperada do servidor');
    }
  }

  String _base(String baseUrl) {
    if (!isValidBaseUrl(baseUrl)) throw const LlmException('URL base inválida');
    return baseUrl
        .trim()
        .replaceAll(RegExp(r'/+$'), '')
        .replaceAll(RegExp(r'/(chat/completions|messages)$'), '');
  }

  Map<String, String> _headers(String? key) => {
        'Content-Type': 'application/json',
        if (key != null && key.isNotEmpty) 'Authorization': 'Bearer $key',
      };

  Future<String> _openAi(
    String base,
    Map<String, Object?> payload,
    String? key,
  ) async {
    final body = await _send(
      () => _client.post(
        Uri.parse('$base/chat/completions'),
        headers: _headers(key),
        body: jsonEncode(payload),
      ),
      key,
    );
    try {
      final content = (body['choices'] as List).first['message']['content'];
      return _nonEmpty(content);
    } on Object {
      throw const LlmException('resposta inesperada do servidor');
    }
  }

  Future<String> _anthropic(
    String base,
    String model,
    List<Map<String, String>> messages,
    String? key,
  ) async {
    final system = [
      for (final m in messages)
        if (m['role'] == 'system') m['content'],
    ].join('\n\n');
    final body = await _send(
      () => _client.post(
        Uri.parse('$base/messages'),
        headers: {..._headers(key), 'anthropic-version': '2023-06-01'},
        body: jsonEncode({
          'model': model,
          'max_tokens': 8192,
          if (system.isNotEmpty) 'system': system,
          'messages': [
            for (final m in messages)
              if (m['role'] != 'system') m,
          ],
        }),
      ),
      key,
    );
    try {
      return _nonEmpty([
        for (final b in body['content'] as List)
          if ((b as Map)['type'] == 'text') b['text'] as String,
      ].join());
    } on Object {
      throw const LlmException('resposta inesperada do servidor');
    }
  }

  static String _nonEmpty(Object? content) {
    if (content is! String || content.trim().isEmpty) {
      throw const FormatException('vazio');
    }
    return content;
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
    String? key,
  ) async {
    final http.Response res;
    try {
      res = await request().timeout(timeout);
    } on Exception catch (e) {
      // Não inclui `e.toString()` cru: algumas libs ecoam headers/URL.
      throw LlmException('falha de rede (${e.runtimeType})');
    }
    if (res.statusCode != 200) {
      throw LlmException(
        'HTTP ${res.statusCode}',
        statusCode: res.statusCode,
        detail: _errorDetail(res, key),
      );
    }
    try {
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } on Object {
      throw const LlmException('resposta inesperada do servidor');
    }
  }

  static String? _errorDetail(http.Response res, String? key) {
    var text = utf8.decode(res.bodyBytes, allowMalformed: true);
    try {
      final error = (jsonDecode(text) as Map)['error'];
      text = error is Map ? '${error['message']}' : '${error ?? text}';
    } on Object {
      // Corpo não é JSON: usa o texto cru.
    }
    if (key != null && key.isNotEmpty) text = text.replaceAll(key, '***');
    text = text.trim();
    if (text.isEmpty) return null;
    return text.length > 300 ? '${text.substring(0, 300)}…' : text;
  }

  void close() => _client.close();
}

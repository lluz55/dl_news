import 'dart:convert';

import 'package:http/http.dart' as http;

/// Cliente da API pública do Hacker News
/// (`https://hacker-news.firebaseio.com/v0/`) — sem autenticação, sem
/// limite de taxa documentado. Só busca conteúdo; nunca escreve (a API do
/// HN é read-only).
class HnApiClient {
  HnApiClient({http.Client? client}) : _client = client ?? http.Client();

  static const _base = 'https://hacker-news.firebaseio.com/v0';

  final http.Client _client;

  Future<List<int>> fetchTopStoryIds() =>
      _fetchIntList('$_base/topstories.json');

  Future<List<int>> fetchNewStoryIds() =>
      _fetchIntList('$_base/newstories.json');

  /// Retorna `null` se o item não existe (mais) — a API do HN devolve o
  /// literal `null` em vez de 404 nesse caso.
  Future<Map<String, dynamic>?> fetchItem(int id) async {
    final response = await _client.get(Uri.parse('$_base/item/$id.json'));
    if (response.statusCode != 200) {
      throw HnApiException('GET item/$id.json → HTTP ${response.statusCode}');
    }
    if (response.body == 'null') return null;
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<List<int>> _fetchIntList(String url) async {
    final response = await _client.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw HnApiException('GET $url → HTTP ${response.statusCode}');
    }
    return (jsonDecode(response.body) as List<dynamic>).cast<int>();
  }

  void close() => _client.close();
}

class HnApiException implements Exception {
  HnApiException(this.message);

  final String message;

  @override
  String toString() => 'HnApiException: $message';
}

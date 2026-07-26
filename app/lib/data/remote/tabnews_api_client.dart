import 'dart:convert';

import 'package:http/http.dart' as http;

class TabNewsApiClient {
  TabNewsApiClient({http.Client? client}) : _client = client ?? http.Client();

  static const _base = 'https://www.tabnews.com.br/api/v1';

  final http.Client _client;

  static const _defaultPageSize = 30;

  Future<List<Map<String, dynamic>>> fetchContents({
    int page = 1,
    int perPage = _defaultPageSize,
  }) async {
    final uri = Uri.parse('$_base/contents').replace(
      queryParameters: {
        'page': '$page',
        'per_page': '$perPage',
        'strategy': 'relevant',
      },
    );
    final response = await _client.get(uri);
    if (response.statusCode != 200) {
      throw TabNewsApiException(
        'GET contents?page=$page&per_page=$perPage → HTTP ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchPost(
    String username,
    String slug,
  ) async {
    final response =
        await _client.get(Uri.parse('$_base/contents/$username/$slug'));
    if (response.statusCode != 200) {
      throw TabNewsApiException(
        'GET contents/$username/$slug → HTTP ${response.statusCode}',
      );
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchChildren(
    String username,
    String slug,
  ) async {
    final response = await _client
        .get(Uri.parse('$_base/contents/$username/$slug/children'));
    if (response.statusCode != 200) {
      throw TabNewsApiException(
        'GET contents/$username/$slug/children → HTTP ${response.statusCode}',
      );
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .cast<Map<String, dynamic>>();
  }

  void close() => _client.close();
}

class TabNewsApiException implements Exception {
  TabNewsApiException(this.message);

  final String message;

  @override
  String toString() => 'TabNewsApiException: $message';
}

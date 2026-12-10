import 'package:http/http.dart' as http;

/// Busca o corpo bruto de um feed RSS/Atom. Parse happens isolado do I/O
/// (ver `rss_parser.dart`) para rodar em `compute()` sem tocar rede.
class RssApiClient {
  RssApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// User-Agent explícito: alguns agregadores (Google News) servem
  /// content-negotiation agressiva com UAs de biblioteca; um UA identificável
  /// evita 403s intermitentes.
  static const _userAgent = 'DLNews (RSS reader)';

  Future<String> fetch(String url) async {
    final response = await _client.get(
      Uri.parse(url),
      headers: const {'User-Agent': _userAgent},
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw RssFetchException(url, response.statusCode);
    }
    return response.body;
  }

  /// Baixa um recurso binário (imagem para o cache offline), com teto de
  /// tamanho: respostas maiores que [maxBytes] são descartadas.
  Future<List<int>> fetchBytes(String url,
      {int maxBytes = 5 * 1024 * 1024}) async {
    final response = await _client.get(
      Uri.parse(url),
      headers: const {'User-Agent': _userAgent},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw RssFetchException(url, response.statusCode);
    }
    if (response.bodyBytes.length > maxBytes) return const [];
    return response.bodyBytes;
  }

  void close() => _client.close();
}

class RssFetchException implements Exception {
  const RssFetchException(this.url, this.statusCode);

  final String url;
  final int statusCode;

  @override
  String toString() => 'RssFetchException($statusCode em $url)';
}

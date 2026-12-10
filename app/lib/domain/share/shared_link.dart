/// Extrai a primeira URL http(s) de um texto compartilhado (o texto do
/// "Compartilhar" de apps costuma ser "Título https://…"). Remove pontuação
/// final comum. `null` se não houver URL.
String? extractSharedUrl(String? text) {
  if (text == null) return null;
  final m =
      RegExp(r'https?://[^\s<>"]+', caseSensitive: false).firstMatch(text);
  if (m == null) return null;
  var url = m.group(0)!;
  while (url.isNotEmpty && '.,;:!?)]}\'"'.contains(url[url.length - 1])) {
    url = url.substring(0, url.length - 1);
  }
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  return url;
}

/// `<title>` (ou `og:title`) da página, decodificado; `null` se ausente.
String? extractPageTitle(String html) {
  final og = RegExp(
    r'''<meta\b[^>]*property\s*=\s*["']og:title["'][^>]*content\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  ).firstMatch(html);
  final raw = og?.group(1) ??
      RegExp(r'<title\b[^>]*>([\s\S]*?)</title\s*>', caseSensitive: false)
          .firstMatch(html)
          ?.group(1);
  if (raw == null) return null;
  final t = raw
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return t.isEmpty ? null : t;
}

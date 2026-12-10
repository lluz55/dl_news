/// Descobre as imagens de uma matéria (HTML bruto) para o cache offline.
/// Sem parser HTML (regex, como `extractArticleText`); roda em `compute()`.
///
/// Retorna URLs absolutas http(s), sem duplicatas, na ordem do documento
/// (a imagem `og:image` primeiro), descartando data URIs, SVG, pixels de
/// rastreio (width/height ≤ 2) e ícones pequenos (< 100px declarados).
List<String> extractArticleImages(
  String html, {
  required String baseUrl,
  int max = 6,
}) {
  final base = Uri.tryParse(baseUrl);
  final out = <String>[];
  final seen = <String>{};

  void add(String? raw) {
    if (raw == null || out.length >= max) return;
    final src = raw.trim().replaceAll('&amp;', '&');
    if (src.isEmpty || src.startsWith('data:')) return;
    final uri = base != null ? base.resolve(src) : Uri.tryParse(src);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return;
    if (uri.path.toLowerCase().endsWith('.svg')) return;
    final s = uri.toString();
    if (seen.add(s)) out.add(s);
  }

  final og = RegExp(
    r'''<meta\b[^>]*property\s*=\s*["']og:image["'][^>]*content\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  ).firstMatch(html);
  add(og?.group(1));

  final noise = RegExp(
    r'<(script|style|noscript|nav|header|footer|aside|form)\b[^>]*>[\s\S]*?</\1\s*>',
    caseSensitive: false,
  );
  var doc = html.replaceAll(noise, ' ');
  final scope =
      RegExp(r'<article\b[^>]*>([\s\S]*?)</article\s*>', caseSensitive: false)
              .firstMatch(doc)
              ?.group(1) ??
          RegExp(r'<main\b[^>]*>([\s\S]*?)</main\s*>', caseSensitive: false)
              .firstMatch(doc)
              ?.group(1) ??
          doc;

  String? attr(String tag, String name) => RegExp(
        '\\b$name\\s*=\\s*["\']([^"\']*)["\']',
        caseSensitive: false,
      ).firstMatch(tag)?.group(1);

  for (final m
      in RegExp(r'<img\b[^>]*>', caseSensitive: false).allMatches(scope)) {
    final tag = m.group(0)!;
    final w = int.tryParse(attr(tag, 'width') ?? '');
    final h = int.tryParse(attr(tag, 'height') ?? '');
    if ((w != null && w < 100) || (h != null && h < 100)) continue;
    add(attr(tag, 'data-src') ?? attr(tag, 'src'));
  }
  return out;
}

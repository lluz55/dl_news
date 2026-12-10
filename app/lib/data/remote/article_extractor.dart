/// Extração "modo leitura" do texto de uma matéria a partir do HTML bruto,
/// sem dependência de parser HTML: remove blocos não-textuais, restringe ao
/// `<article>` (ou `<main>`/`<body>`) e coleta parágrafos e subtítulos.
///
/// Retorna null quando o resultado é curto demais para ser a matéria (ex.:
/// página de redirecionamento do Google News, paywall, SPA) — a UI então
/// mostra o resumo e oferece abrir no navegador. Roda em `compute()`.
String? extractArticleText(String html) {
  var doc = html.replaceAll(
    RegExp(
      r'<(script|style|noscript|svg|nav|header|footer|aside|form|figure|iframe)'
      r'\b[^>]*>[\s\S]*?</\1\s*>',
      caseSensitive: false,
    ),
    ' ',
  );
  doc = doc.replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');

  final scope = _firstBlock(doc, 'article') ??
      _firstBlock(doc, 'main') ??
      _firstBlock(doc, 'body') ??
      doc;

  final blocks = <String>[];
  final blockRe = RegExp(
    r'<(p|h2|h3|li|blockquote)\b[^>]*>([\s\S]*?)</\1\s*>',
    caseSensitive: false,
  );
  for (final m in blockRe.allMatches(scope)) {
    final text = _toPlainText(m.group(2)!);
    final tag = m.group(1)!.toLowerCase();
    // Parágrafos muito curtos costumam ser legenda/crédito/botão.
    if (tag == 'p' && text.length < 40) continue;
    if (text.isEmpty) continue;
    blocks.add(tag == 'li' ? '• $text' : text);
  }

  final paragraphs = blocks.where((b) => !b.startsWith('•')).length;
  final total = blocks.fold<int>(0, (sum, b) => sum + b.length);
  if (paragraphs < 3 || total < 500) return null;
  return blocks.join('\n\n');
}

String? _firstBlock(String doc, String tag) {
  final m = RegExp(
    '<$tag\\b[^>]*>([\\s\\S]*?)</$tag\\s*>',
    caseSensitive: false,
  ).firstMatch(doc);
  return m?.group(1);
}

String _toPlainText(String html) {
  final noTags = html.replaceAll(RegExp(r'<[^>]*>'), '');
  return noTags
      .replaceAllMapped(
        RegExp(r'&#(x?)([0-9a-fA-F]+);'),
        (m) {
          final code =
              int.tryParse(m.group(2)!, radix: m.group(1)!.isEmpty ? 10 : 16);
          return code == null ? '' : String.fromCharCode(code);
        },
      )
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

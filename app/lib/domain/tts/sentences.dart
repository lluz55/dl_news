/// Divide [text] em trechos falados: por parágrafo e por fim de frase, com
/// teto de [maxLen] caracteres (motores neurais sintetizam por frase; trechos
/// curtos reduzem a latência até o primeiro áudio e permitem pausar/pular).
List<String> splitSentences(String text, {int maxLen = 280}) {
  final out = <String>[];
  for (final para in text.split(RegExp(r'\n\s*\n|\r?\n'))) {
    final p = para.trim();
    if (p.isEmpty) continue;
    final parts =
        p.split(RegExp(r'(?<=[.!?…])\s+(?=[\p{Lu}\d"“(])', unicode: true));
    var buf = '';
    void flush() {
      if (buf.trim().isNotEmpty) out.add(buf.trim());
      buf = '';
    }

    for (final raw in parts) {
      final s = raw.trim();
      if (s.isEmpty) continue;
      if (s.length > maxLen) {
        flush();
        out.addAll(_hardSplit(s, maxLen));
        continue;
      }
      // Junta frases muito curtas ("Sr. Silva", "Ok.") à vizinha.
      if (buf.isNotEmpty && buf.length + 1 + s.length > maxLen) flush();
      buf = buf.isEmpty ? s : '$buf $s';
      if (buf.length >= 60) flush();
    }
    flush();
  }
  return out;
}

List<String> _hardSplit(String s, int maxLen) {
  final out = <String>[];
  var rest = s;
  while (rest.length > maxLen) {
    var cut = rest.lastIndexOf(RegExp(r'[,;:]\s'), maxLen);
    if (cut < maxLen ~/ 2) cut = rest.lastIndexOf(' ', maxLen);
    if (cut <= 0) cut = maxLen;
    out.add(rest.substring(0, cut + 1).trim());
    rest = rest.substring(cut + 1).trim();
  }
  if (rest.isNotEmpty) out.add(rest);
  return out;
}

/// Texto simples a partir de Markdown (digest): tira marcadores, links e
/// código, para a voz não ler símbolos.
String stripMarkdown(String md) {
  var t = md
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'^\s{0,3}#{1,6}\s*', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*\d+\.\s+', multiLine: true), '')
      .replaceAll(RegExp(r'[*_`>~]+'), '');
  t = t.replaceAll(RegExp(r'[ \t]+'), ' ');
  return t.trim();
}

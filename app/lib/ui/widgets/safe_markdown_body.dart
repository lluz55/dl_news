import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

/// Matches one level of blockquote (`>`) or list (`-`, `*`, `+`, `1.`, `1)`)
/// nesting at the current parse position. No `^` anchor: `matchAsPrefix`
/// already anchors to its `start` argument, and `^` only matches index 0 of
/// the whole string, silently breaking the match at every position beyond it.
final RegExp _nestingMarker =
    RegExp(r'(?:>[ \t]?|[-*+][ \t]|\d{1,9}[.)][ \t])');

/// The `markdown` package recurses once per nesting level when parsing
/// blockquotes and lists, with no depth limit (block_syntaxes/blockquote_syntax.dart,
/// list_syntax.dart). A single line like `'>' * 5000` blows the native call
/// stack instead of raising a catchable Dart error, crashing the whole engine.
/// This caps nesting per line before the text reaches [MarkdownBody].
String sanitizeMarkdownNesting(String source, {int maxDepth = 24}) {
  final lines = source.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    var pos = 0;
    var depth = 0;
    while (depth < maxDepth) {
      final match = _nestingMarker.matchAsPrefix(line, pos);
      if (match == null) break;
      pos = match.end;
      depth++;
    }
    if (depth == maxDepth && _nestingMarker.matchAsPrefix(line, pos) != null) {
      lines[i] = '${line.substring(0, pos)}\\${line.substring(pos)}';
    }
  }
  return lines.join('\n');
}

/// Drop-in [MarkdownBody] replacement for rendering untrusted, user-generated
/// content (forum posts/comments), guarded against the unbounded-recursion
/// crash described in [sanitizeMarkdownNesting].
class SafeMarkdownBody extends StatelessWidget {
  const SafeMarkdownBody({
    super.key,
    required this.data,
    this.selectable = false,
    this.onTapLink,
    this.styleSheet,
  });

  final String data;
  final bool selectable;
  final MarkdownTapLinkCallback? onTapLink;
  final MarkdownStyleSheet? styleSheet;

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: sanitizeMarkdownNesting(data),
      selectable: selectable,
      onTapLink: onTapLink,
      styleSheet: styleSheet,
    );
  }
}

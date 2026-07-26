import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;

import 'package:dl_news/ui/widgets/safe_markdown_body.dart';

void main() {
  group('sanitizeMarkdownNesting', () {
    test('leaves normal comment markdown untouched', () {
      const body = '> quoting the parent\n\n- item 1\n- item 2\n\n**bold**';
      expect(sanitizeMarkdownNesting(body), body);
    });

    test('caps a pathological run of blockquote markers', () {
      // 300k raw '>' chars reliably crashes the whole test process (SIGTERM,
      // not a catchable Dart error) when parsed unsanitized — that's the bug
      // this guards against. See comment on sanitizeMarkdownNesting.
      final malicious = '${'>' * 300000}text';
      final sanitized = sanitizeMarkdownNesting(malicious);

      final html = md.markdownToHtml(sanitized);
      expect('<blockquote>'.allMatches(html).length, lessThanOrEqualTo(24));
    });

    test('caps a pathological run of list markers', () {
      final malicious = '${'- ' * 300000}text';
      final sanitized = sanitizeMarkdownNesting(malicious);

      expect(() => md.markdownToHtml(sanitized), returnsNormally);
    });
  });
}

String stripHtml(String html) {
  final withBreaks = html.replaceAll(
    RegExp(r'<p>', caseSensitive: false),
    '\n\n',
  );
  final withoutTags = withBreaks.replaceAll(RegExp(r'<[^>]*>'), '');
  return withoutTags
      .replaceAll('&#x27;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&')
      .replaceAll('&gt;', '>')
      .replaceAll('&lt;', '<')
      .trim();
}

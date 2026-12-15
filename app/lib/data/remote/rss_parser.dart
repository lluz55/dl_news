import 'package:xml/xml.dart';

import '../../domain/rss/rss_category.dart';
import '../../domain/rss/rss_item.dart';

/// Parser RSS 2.0 / Atom / RDF mínimo (suficiente para o catálogo em
/// `rss_category.dart`): extrai título, link, data e resumo por item.
///
/// Sem `package:webfeed` — ele puxa mais dependências transitivas do que o
/// necessário (perf/bundle, AGENTS.md); `xml` cobre tudo que usamos aqui.
class RssParser {
  RssParser({required this.category, required this.sourceName});

  final RssCategory category;
  final String sourceName;

  List<RssItem> parse(String xmlText) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(xmlText);
    } on XmlException {
      return const [];
    }

    final root = doc.rootElement;
    return switch (root.name.local) {
      'rss' => _parseRssItems(root),
      'RDF' => _parseRssItems(root),
      'feed' => _parseAtomEntries(root),
      _ => const [],
    };
  }

  List<RssItem> _parseRssItems(XmlElement root) {
    final channel = root.findElements('channel').firstOrNull ?? root;
    final items = channel.findElements('item');
    return items.map(_itemFromRss).whereType<RssItem>().toList(growable: false);
  }

  RssItem? _itemFromRss(XmlElement item) {
    final title = _clean(item.findElements('title').firstOrNull?.innerText);
    var link = _clean(item.findElements('link').firstOrNull?.innerText) ??
        _clean(item.getAttribute('link')) ?? // RDF/SimpleDC
        _firstAtomHref(item.findElements('atom:link', namespace: _atomNs)) ??
        _clean(item.findElements('guid').firstOrNull?.innerText);
    if (title == null || link == null) return null;

    final dateText = item.findElements('pubDate').firstOrNull?.innerText ??
        item.findElements('dc:date', namespace: _dcNs).firstOrNull?.innerText ??
        item
            .findElements('atom:updated', namespace: _atomNs)
            .firstOrNull
            ?.innerText;

    final summary = _stripHtml(
      _decodeCdata(
        item.findElements('description').firstOrNull?.innerText ??
            item
                .findElements('content:encoded', namespace: _contentNs)
                .firstOrNull
                ?.innerText ??
            item
                .findElements('atom:summary', namespace: _atomNs)
                .firstOrNull
                ?.innerText ??
            '',
      ),
    );

    final enclosure = item.findElements('enclosure').firstOrNull;
    final mediaType = _clean(enclosure?.getAttribute('type'));
    final mediaUrl = (mediaType ?? 'audio').startsWith('audio')
        ? _clean(enclosure?.getAttribute('url'))
        : null;

    return RssItem(
      category: category,
      sourceName: sourceName,
      title: title,
      link: link,
      publishedAt: _parseDate(dateText),
      summary: summary.isEmpty ? null : summary,
      imageUrl: _imageOf(item, link),
      mediaUrl: mediaUrl,
      mediaType: mediaUrl == null ? null : (mediaType ?? 'audio/mpeg'),
      durationSeconds: mediaUrl == null
          ? null
          : _parseDuration(_localChild(item, 'duration')),
    );
  }

  List<RssItem> _parseAtomEntries(XmlElement feed) {
    return feed
        .findElements('entry')
        .map(_itemFromAtom)
        .whereType<RssItem>()
        .toList(growable: false);
  }

  RssItem? _itemFromAtom(XmlElement entry) {
    final title = _clean(entry.findElements('title').firstOrNull?.innerText);
    final link = _firstAtomHref(entry.findElements('link')) ??
        _clean(entry.findElements('id').firstOrNull?.innerText);
    if (title == null || link == null) return null;

    final dateText = entry.findElements('published').firstOrNull?.innerText ??
        entry.findElements('updated').firstOrNull?.innerText;
    final summary = _stripHtml(_decodeCdata(
      entry.findElements('summary').firstOrNull?.innerText ??
          entry.findElements('content').firstOrNull?.innerText ??
          _localDescendant(entry, 'description') ??
          '',
    ));

    return RssItem(
      category: category,
      sourceName: sourceName,
      title: title,
      link: link,
      publishedAt: _parseDate(dateText),
      summary: summary.isEmpty ? null : summary,
      imageUrl: _imageOf(entry, link),
    );
  }

  String? _firstAtomHref(Iterable<XmlElement> links) {
    for (final l in links) {
      final rel = l.getAttribute('rel');
      if (rel != null && rel != 'alternate') continue;
      final href = _clean(l.getAttribute('href'));
      if (href != null) return href;
    }
    return null;
  }
}

/// Capa do item: `media:content`/`media:thumbnail` (inclui o `media:group`
/// do YouTube), `<enclosure image/*>` ou o primeiro `<img>` do HTML embutido.
String? _imageOf(XmlElement item, String link) {
  String? found;
  for (final e in item.descendantElements) {
    final name = e.name.local;
    final type = e.getAttribute('type') ?? '';
    final medium = e.getAttribute('medium') ?? '';
    final isMedia = e.name.prefix == 'media' &&
        (name == 'thumbnail' ||
            (name == 'content' &&
                (medium == 'image' ||
                    type.startsWith('image') ||
                    (medium.isEmpty && type.isEmpty))));
    if (isMedia || (name == 'enclosure' && type.startsWith('image'))) {
      found = _clean(e.getAttribute('url'));
      if (found != null) break;
    }
  }
  if (found == null) {
    for (final e in item.childElements) {
      if (!const ['description', 'encoded', 'content', 'summary']
          .contains(e.name.local)) {
        continue;
      }
      found = RegExp(r'''<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']''',
              caseSensitive: false)
          .firstMatch(e.innerText)
          ?.group(1);
      if (found != null) break;
    }
  }
  if (found == null) return null;
  final uri = Uri.tryParse(link)?.resolve(found.replaceAll('&amp;', '&'));
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  return uri.toString();
}

/// Primeiro filho direto com nome local [name] (ignora namespace: itunes:,
/// media: etc.).
String? _localChild(XmlElement el, String name) =>
    el.childElements.where((c) => c.name.local == name).firstOrNull?.innerText;

String? _localDescendant(XmlElement el, String name) => el.descendantElements
    .where((c) => c.name.local == name)
    .firstOrNull
    ?.innerText;

/// `itunes:duration`: segundos, `MM:SS` ou `HH:MM:SS`.
int? _parseDuration(String? text) {
  final t = text?.trim();
  if (t == null || t.isEmpty) return null;
  final parts = t.split(':').map(int.tryParse).toList();
  if (parts.any((p) => p == null) || parts.length > 3) return null;
  var secs = 0;
  for (final p in parts) {
    secs = secs * 60 + p!;
  }
  return secs;
}

const _atomNs = 'http://www.w3.org/2005/Atom';
const _dcNs = 'http://purl.org/dc/elements/1.1/';
const _contentNs = 'http://purl.org/rss/1.0/modules/content/';

String? _clean(String? text) {
  final t = text?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// `xml` já descarta a wrapper do CDATA, mas deixa as entidades `&amp;`
/// &c. dentro do texto de elementos com HTML escapado (padrão comum em
/// description). `XmlDocument` não reescapa manualmente essas dentro de
/// CDATA — desembrulha as que sobrarem literais.
String _decodeCdata(String text) => text;

/// Resumo é exibido como texto simples — remove tags de HTML embutido.
String _stripHtml(String html) {
  final noTags = html.replaceAll(RegExp(r'<[^>]*>'), ' ');
  final unescaped = noTags
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAllMapped(RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)));
  return unescaped.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// `DateTime.parse` tolerante a RFC-822 (RSS) e ISO-8601 (Atom).
DateTime? _parseDate(String? text) {
  final t = text?.trim();
  if (t == null || t.isEmpty) return null;
  final iso = DateTime.tryParse(t);
  if (iso != null) return iso.toUtc();
  return _parseRfc822(t);
}

const _rfc822Months = {
  'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6, //
  'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
};

/// RFC-822 sem `intl` (ex.: "Wed, 09 Sep 2026 21:07:27 +0000" ou com tz
/// abreviada — offsets nominais são ignorados, aceita apenas numérico ±HHMM;
/// feeds reais do catálogo usam numérico ou Z).
DateTime? _parseRfc822(String text) {
  final match = RegExp(
    r'(\d{1,2})\s+([A-Za-z]{3})\w*\s+(\d{4})\s+(\d{2}):(\d{2})(?::(\d{2}))?\b'
    r'(?:\s*([+-]\d{4})\b)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final monthKey = match.group(2)!.substring(0, 1).toUpperCase() +
      match.group(2)!.substring(1).toLowerCase();
  final month = _rfc822Months[monthKey];
  if (month == null) return null;
  final wallClock = DateTime.utc(
    int.parse(match.group(3)!),
    month,
    int.parse(match.group(1)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6) ?? '0'),
  );
  final offset = match.group(7);
  if (offset == null) return wallClock; // sem tz: assume UTC
  final sign = offset.startsWith('-') ? -1 : 1;
  final hh = int.parse(offset.substring(1, 3));
  final mm = int.parse(offset.substring(3, 5));
  // UTC = relógio local - offset (ex.: 18:07 -0300 -> 18:07 + 3h = 21:07 UTC).
  return wallClock.subtract(Duration(hours: sign * hh, minutes: sign * mm));
}

/// Payload + parser estático para `compute(RssParserJob.parse, job)` — o
/// closure de `RssParser` não é enviável entre isolates, a classe sim (as
/// deps — [RssCategory] e [sourceName] — são primitivas/enum).
class RssParserJob {
  const RssParserJob({
    required this.xml,
    required this.category,
    required this.sourceName,
  });

  final String xml;
  final RssCategory category;
  final String sourceName;

  static List<RssItem> parse(RssParserJob job) => RssParser(
        category: job.category,
        sourceName: job.sourceName,
      ).parse(job.xml);
}

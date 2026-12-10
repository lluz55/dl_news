import 'package:xml/xml.dart';

/// Feed lido de/escrito para OPML (padrão de troca entre leitores de RSS).
class OpmlFeed {
  const OpmlFeed({required this.title, required this.url, this.folder});

  final String title;
  final String url;

  /// Nome da pasta (outline pai) quando existe.
  final String? folder;
}

class OpmlFormatException implements Exception {
  const OpmlFormatException(this.message);

  final String message;

  @override
  String toString() => 'OpmlFormatException: $message';
}

/// Lê um OPML 1.0/2.0. Achata pastas (outlines sem `xmlUrl`) guardando o
/// nome da pasta; ignora entradas sem URL http(s); remove URLs repetidas.
/// Lança [OpmlFormatException] se não for OPML.
List<OpmlFeed> parseOpml(String source) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(source);
  } on XmlException catch (e) {
    throw OpmlFormatException(e.message);
  }
  if (doc.rootElement.name.local.toLowerCase() != 'opml') {
    throw const OpmlFormatException('raiz não é <opml>');
  }
  final body = doc.rootElement.findElements('body').firstOrNull;
  if (body == null) return const [];

  final seen = <String>{};
  final out = <OpmlFeed>[];
  void walk(XmlElement el, String? folder) {
    for (final o in el.findElements('outline')) {
      final url =
          (o.getAttribute('xmlUrl') ?? o.getAttribute('xmlurl'))?.trim();
      final title =
          (o.getAttribute('title') ?? o.getAttribute('text') ?? '').trim();
      if (url != null && url.isNotEmpty) {
        final uri = Uri.tryParse(url);
        if (uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            seen.add(url)) {
          out.add(OpmlFeed(
            title: title.isEmpty ? uri.host : title,
            url: url,
            folder: folder,
          ));
        }
      } else {
        walk(o, title.isEmpty ? folder : title);
      }
    }
  }

  walk(body, null);
  return out;
}

/// Gera OPML 2.0 com pastas por [OpmlFeed.folder].
String writeOpml(List<OpmlFeed> feeds, {String title = 'dl_news'}) {
  final b = XmlBuilder();
  b.processing('xml', 'version="1.0" encoding="UTF-8"');
  b.element('opml', attributes: {'version': '2.0'}, nest: () {
    b.element('head', nest: () => b.element('title', nest: title));
    b.element('body', nest: () {
      void feed(OpmlFeed f) => b.element('outline', attributes: {
            'type': 'rss',
            'text': f.title,
            'title': f.title,
            'xmlUrl': f.url,
          });
      for (final f in feeds.where((f) => f.folder == null)) {
        feed(f);
      }
      final folders = {
        for (final f in feeds)
          if (f.folder != null) f.folder!
      };
      for (final folder in folders) {
        b.element('outline', attributes: {'text': folder, 'title': folder},
            nest: () {
          for (final f in feeds.where((f) => f.folder == folder)) {
            feed(f);
          }
        });
      }
    });
  });
  return b.buildDocument().toXmlString(pretty: true);
}

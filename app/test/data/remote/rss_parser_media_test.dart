import 'package:dl_news/data/remote/rss_parser.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final parser = RssParser(category: RssCategory.tecnologia, sourceName: 'X');

  test('podcast: enclosure de áudio e itunes:duration', () {
    final items = parser.parse('''<?xml version="1.0"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"><channel>
  <item>
    <title>Episódio 1</title><link>https://pod.example/1</link>
    <enclosure url="https://cdn.example/1.mp3" type="audio/mpeg" length="123"/>
    <itunes:duration>01:02:03</itunes:duration>
  </item>
  <item>
    <title>Com imagem</title><link>https://pod.example/2</link>
    <enclosure url="https://cdn.example/2.jpg" type="image/jpeg"/>
  </item>
</channel></rss>''');
    expect(items[0].mediaUrl, 'https://cdn.example/1.mp3');
    expect(items[0].durationSeconds, 3723);
    expect(items[0].isPodcast, isTrue);
    expect(items[1].mediaUrl, isNull);
  });

  test('YouTube Atom: link do vídeo e descrição de media:group', () {
    final items = parser.parse('''<?xml version="1.0"?>
<feed xmlns:yt="http://www.youtube.com/xml/schemas/2015" xmlns:media="http://search.yahoo.com/mrss/" xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <id>yt:video:abc</id><title>Vídeo</title>
    <link rel="alternate" href="https://www.youtube.com/watch?v=abc"/>
    <published>2026-12-01T10:00:00+00:00</published>
    <media:group><media:description>Descrição do vídeo</media:description></media:group>
  </entry>
</feed>''');
    expect(items.single.link, 'https://www.youtube.com/watch?v=abc');
    expect(items.single.isYoutube, isTrue);
    expect(items.single.summary, 'Descrição do vídeo');
  });
}

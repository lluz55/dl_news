import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/domain/hn/story.dart';

void main() {
  test('fromJson decodifica uma story com URL externa', () {
    final story = Story.fromJson({
      'id': 1,
      'title': 'Título',
      'url': 'https://example.com/artigo',
      'by': 'fulano',
      'score': 100,
      'descendants': 5,
      'time': 1700000000,
      'kids': [2, 3],
    });

    expect(story.id, 1);
    expect(story.title, 'Título');
    expect(story.urlHost, 'example.com');
    expect(story.by, 'fulano');
    expect(story.score, 100);
    expect(story.descendants, 5);
    expect(story.kids, [2, 3]);
    expect(story.text, isNull);
  });

  test('fromJson decodifica um post Ask HN (sem URL, com texto)', () {
    final story = Story.fromJson({
      'id': 2,
      'title': 'Ask HN: pergunta',
      'by': 'fulano',
      'score': 10,
      'descendants': 0,
      'time': 1700000000,
      'text': '<p>corpo do post</p>',
    });

    expect(story.url, isNull);
    expect(story.urlHost, isNull);
    expect(story.text, contains('corpo do post'));
    expect(story.kids, isEmpty);
  });

  test('urlHost é null para URL inválida', () {
    final story = Story.fromJson({
      'id': 3,
      'title': 'x',
      'url': 'não é uma url',
      'by': 'x',
      'score': 0,
      'descendants': 0,
      'time': 0,
    });

    expect(story.urlHost, isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/domain/tabnews/comment.dart';

void main() {
  test('fromJson decodifica um comentário sem filhos', () {
    final comment = TabNewsComment.fromJson({
      'id': '512b08c9-c0e6-454d-8996-2139c2db7f5a',
      'owner_username': 'Oletros',
      'body': '<p>Meus 2 cents</p>',
      'published_at': '2026-07-13T17:19:17.176Z',
      'children': [],
      'tabcoins': 2,
    });

    expect(comment.id, '512b08c9-c0e6-454d-8996-2139c2db7f5a');
    expect(comment.ownerUsername, 'Oletros');
    expect(comment.body, contains('Meus 2 cents'));
    expect(comment.children, isEmpty);
    expect(comment.tabcoins, 2);
    expect(comment.deleted, false);
  });

  test('fromJson decodifica um comentário com filhos aninhados', () {
    final comment = TabNewsComment.fromJson({
      'id': 'parent-id',
      'owner_username': 'user1',
      'body': '<p>Comentário pai</p>',
      'published_at': '2026-07-13T17:00:00.000Z',
      'children': [
        {
          'id': 'child-id',
          'owner_username': 'user2',
          'body': '<p>Resposta</p>',
          'published_at': '2026-07-14T11:48:43.800Z',
          'children': [],
          'tabcoins': 1,
        },
      ],
      'tabcoins': 3,
    });

    expect(comment.children.length, 1);
    expect(comment.children.first.ownerUsername, 'user2');
    expect(comment.children.first.body, contains('Resposta'));
    expect(comment.children.first.children, isEmpty);
  });

  test('fromJson marca como deletado quando deleted_at não é nulo', () {
    final comment = TabNewsComment.fromJson({
      'id': 'deleted-id',
      'owner_username': 'user',
      'body': null,
      'published_at': '2026-07-13T17:00:00.000Z',
      'children': [],
      'tabcoins': 0,
      'deleted_at': '2026-07-14T10:00:00.000Z',
    });

    expect(comment.deleted, true);
    expect(comment.body, isNull);
  });
}

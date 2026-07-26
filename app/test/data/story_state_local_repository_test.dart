import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/story_state_local_repository.dart';

void main() {
  late AppDatabase database;
  late StoryStateLocalRepository repository;

  setUp(() async {
    database = await AppDatabase.openInMemory();
    repository = StoryStateLocalRepository(database);
  });

  tearDown(() => database.close());

  test('markRead marca como lido sem afetar favorito', () async {
    await repository.markRead('42');

    expect(await repository.watchReadIds().first, {'42'});
    expect(await repository.watchFavoriteIds().first, isEmpty);
  });

  test('setFavorite marca como favorito sem afetar lido', () async {
    await repository.setFavorite('42', favorite: true);

    expect(await repository.watchFavoriteIds().first, {'42'});
    expect(await repository.watchReadIds().first, isEmpty);
  });

  test('markRead depois de setFavorite preserva o favorito', () async {
    await repository.setFavorite('42', favorite: true);
    await repository.markRead('42');

    expect(await repository.watchFavoriteIds().first, {'42'});
    expect(await repository.watchReadIds().first, {'42'});
  });

  test('setFavorite(false) desfavorita sem desmarcar lido', () async {
    await repository.markRead('42');
    await repository.setFavorite('42', favorite: true);
    await repository.setFavorite('42', favorite: false);

    expect(await repository.watchFavoriteIds().first, isEmpty);
    expect(await repository.watchReadIds().first, {'42'});
  });
}

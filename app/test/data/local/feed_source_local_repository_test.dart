import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/feed_source_local_repository.dart';
import 'package:dl_news/domain/feed_source_settings.dart';

void main() {
  late AppDatabase database;
  late FeedSourceLocalRepository repository;

  setUp(() async {
    database = await AppDatabase.openInMemory();
    repository = FeedSourceLocalRepository(database);
  });

  tearDown(() => database.close());

  test('sem preferências salvas, usa os padrões', () async {
    final settings = await repository.watchSettings().first;
    expect(settings.feedSource, FeedSource.hn);
    expect(settings.onboardingCompleted, isFalse);
    expect(settings.viewMode, FeedViewMode.list);
  });

  test('setViewMode grava cards e watchSettings reflete a mudança', () async {
    await repository.setViewMode(FeedViewMode.cards);
    final settings = await repository.watchSettings().first;
    expect(settings.viewMode, FeedViewMode.cards);
  });

  test('setViewMode(list) volta para list', () async {
    await repository.setViewMode(FeedViewMode.cards);
    await repository.setViewMode(FeedViewMode.list);
    final settings = await repository.watchSettings().first;
    expect(settings.viewMode, FeedViewMode.list);
  });

  test('cada setter só toca a própria coluna (não reseta as demais)', () async {
    await repository.setFeedSource(FeedSource.tabnews);
    await repository.setViewMode(FeedViewMode.cards);
    await repository.completeOnboarding();

    final settings = await repository.watchSettings().first;
    expect(settings.feedSource, FeedSource.tabnews);
    expect(settings.viewMode, FeedViewMode.cards);
    expect(settings.onboardingCompleted, isTrue);
  });

  test('FeedViewModeExtension.fromDb cai em list para valor desconhecido', () {
    expect(FeedViewModeExtension.fromDb('bogus'), FeedViewMode.list);
    expect(FeedViewModeExtension.fromDb('cards'), FeedViewMode.cards);
  });
}

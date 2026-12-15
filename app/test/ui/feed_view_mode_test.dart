import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/data/remote/hn_api_client.dart';
import 'package:dl_news/domain/feed_source_settings.dart';
import 'package:dl_news/domain/hn/hn_providers.dart';
import 'package:dl_news/domain/hn/story.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/rss/rss_item.dart';
import 'package:dl_news/domain/rss/rss_providers.dart';
import 'package:dl_news/domain/search/search_providers.dart';
import 'package:dl_news/domain/tabnews/post.dart';
import 'package:dl_news/ui/onboarding_notifier.dart';
import 'package:dl_news/ui/screens/hn/story_tile.dart';
import 'package:dl_news/ui/screens/rss/rss_item_tile.dart';
import 'package:dl_news/ui/screens/stories_screen.dart';
import 'package:dl_news/ui/screens/tabnews/tabnews_post_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/pump_screen.dart';

void main() {
  late AppDatabase db;
  late LocalIndexDatabase index;
  late List<Override> overrides;

  setUp(() async {
    final both = await Future.wait([
      AppDatabase.openInMemory(),
      LocalIndexDatabase.openInMemory(),
    ]);
    db = both[0] as AppDatabase;
    index = both[1] as LocalIndexDatabase;
    overrides = [
      appDatabaseProvider.overrideWithValue(db),
      localIndexDatabaseProvider.overrideWithValue(index),
    ];
  });

  tearDown(() async {
    await db.close();
    await index.close();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  final rssItem = RssItem(
    category: RssCategory.tecnologia,
    sourceName: 'Fonte Teste',
    title: 'Notícia de teste',
    link: 'https://example.com/noticia',
    publishedAt: DateTime.now().subtract(const Duration(hours: 2)),
    summary: 'Resumo local do item RSS.',
    imageUrl: 'https://example.com/capa.jpg',
  );

  for (final size in [compactSize, mediumSize, expandedSize]) {
    for (final dark in [false, true]) {
      for (final locale in const [Locale('pt'), Locale('en')]) {
        testWidgets(
            'RssItemTile cards e lista ${size.width.toInt()}px '
            '${dark ? 'dark' : 'light'} ${locale.languageCode}',
            (tester) async {
          await pumpScreen(
            tester,
            Scaffold(
              body: RssItemTile(
                item: rssItem,
                viewMode: FeedViewMode.cards,
              ),
            ),
            overrides: overrides,
            size: size,
            dark: dark,
            locale: locale,
          );
          await settle(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Notícia de teste'), findsOneWidget);
          expect(find.text('Resumo local do item RSS.'), findsOneWidget);
          expect(
            tester.widget<Text>(find.text('Notícia de teste')).maxLines,
            2,
          );
          expect(
            tester
                .widget<Text>(find.text('Resumo local do item RSS.'))
                .maxLines,
            3,
          );

          await pumpScreen(
            tester,
            Scaffold(
              body: RssItemTile(
                item: rssItem,
                viewMode: FeedViewMode.list,
              ),
            ),
            overrides: overrides,
            size: size,
            dark: dark,
            locale: locale,
          );
          await settle(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Notícia de teste'), findsOneWidget);
          expect(find.text('Resumo local do item RSS.'), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.text('Resumo local do item RSS.'))
                .maxLines,
            2,
          );
        });
      }
    }
  }

  final tabNewsPost = TabNewsPost(
    id: 'post-1',
    slug: 'post-teste',
    title: 'Post TabNews de teste',
    ownerUsername: 'autor',
    tabcoins: 7,
    childrenDeepCount: 2,
    publishedAt: DateTime.now().subtract(const Duration(minutes: 30)),
    body: '# Título\n\n**texto de teste**',
  );

  for (final size in [compactSize, mediumSize, expandedSize]) {
    for (final dark in [false, true]) {
      testWidgets(
          'TabNewsPostTile cards e lista ${size.width.toInt()}px '
          '${dark ? 'dark' : 'light'}', (tester) async {
        final locale = dark ? const Locale('pt') : const Locale('en');
        await pumpScreen(
          tester,
          Scaffold(
            body: TabNewsPostTile(
              post: tabNewsPost,
              viewMode: FeedViewMode.cards,
            ),
          ),
          overrides: overrides,
          size: size,
          dark: dark,
          locale: locale,
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Post TabNews de teste'), findsOneWidget);
        expect(find.textContaining('texto de teste'), findsOneWidget);
        expect(
          tester.widget<Text>(find.textContaining('texto de teste')).maxLines,
          3,
        );

        await pumpScreen(
          tester,
          Scaffold(
            body: TabNewsPostTile(
              post: tabNewsPost,
              viewMode: FeedViewMode.list,
            ),
          ),
          overrides: overrides,
          size: size,
          dark: dark,
          locale: locale,
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Post TabNews de teste'), findsOneWidget);
        expect(find.textContaining('texto de teste'), findsNothing);
      });
    }
  }

  testWidgets('StoryTile cards mostra trecho do texto; lista não',
      (tester) async {
    final story = Story(
      id: 42,
      title: 'Ask HN: algo',
      by: 'autor',
      score: 10,
      descendants: 3,
      time: DateTime.now().subtract(const Duration(hours: 1)),
      kids: const [],
      text: '<p>Texto <b>rápido</b> do post</p>',
    );

    Future<void> pumpTile(FeedViewMode mode) => pumpScreen(
          tester,
          Scaffold(
            body: StoryTile(storyId: story.id, viewMode: mode),
          ),
          overrides: [
            ...overrides,
            storyProvider.overrideWith((_, __) async => story),
          ],
        );

    await pumpTile(FeedViewMode.cards);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Texto rápido do post'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Texto rápido do post')).maxLines,
      3,
    );

    await pumpTile(FeedViewMode.list);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Texto rápido do post'), findsNothing);
    expect(find.text('Ask HN: algo'), findsOneWidget);
  });

  testWidgets('StoriesScreen alterna Lista/Cards na AppBar e persiste no banco',
      (tester) async {
    onboardingNotifier.value = true;
    addTearDown(() => onboardingNotifier.value = false);

    await pumpScreen(
      tester,
      const StoriesScreen(),
      overrides: [
        ...overrides,
        hnApiClientProvider.overrideWithValue(
          HnApiClient(
            client: MockClient((request) async => http.Response('[]', 200)),
          ),
        ),
        rssScheduleProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.grid_view_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byIcon(Icons.view_list_outlined), findsOneWidget);
    final cards = await tester.runAsync(() => db.crdt.query(
          "SELECT feed_view_mode FROM app_preferences WHERE id='app'",
        ));
    expect(cards!.single['feed_view_mode'], 'cards');

    await tester.tap(find.byIcon(Icons.view_list_outlined));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byIcon(Icons.grid_view_outlined), findsOneWidget);
    final list = await tester.runAsync(() => db.crdt.query(
          "SELECT feed_view_mode FROM app_preferences WHERE id='app'",
        ));
    expect(list!.single['feed_view_mode'], 'list');
    expect(tester.takeException(), isNull);
  });
}

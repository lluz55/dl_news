import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/domain/search/search_providers.dart';
import 'package:dl_news/ui/screens/rss/rss_toolbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_screen.dart';

void main() {
  late AppDatabase db;
  late LocalIndexDatabase index;

  setUp(() async {
    db = await AppDatabase.openInMemory();
    index = await LocalIndexDatabase.openInMemory();
  });
  tearDown(() async {
    await db.close();
    await index.close();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  for (final size in [compactSize, mediumSize, expandedSize]) {
    for (final dark in [false, true]) {
      testWidgets(
          'filtro com vários temas ${size.width.toInt()}px '
          '${dark ? 'dark' : 'light'}', (tester) async {
        await pumpScreen(
          tester,
          const Scaffold(
            body: RssToolbar(lastAggregation: null, items: []),
          ),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            localIndexDatabaseProvider.overrideWithValue(index),
          ],
          size: size,
          dark: dark,
          locale: dark ? const Locale('pt') : const Locale('en'),
        );
        await settle(tester);
        await tester.tap(find.byIcon(Icons.tune));
        await settle(tester);

        final chips = find.byType(FilterChip);
        await tester.tap(chips.at(0));
        await tester.tap(chips.at(1));
        await tester.pump();
        expect(
          tester.widgetList<FilterChip>(chips).where((c) => c.selected),
          hasLength(2),
        );

        // Segunda fileira: "ver primeiro", persistida no store.
        final priority = chips.at(RssCategory.values.length);
        await tester.ensureVisible(priority);
        await tester.tap(priority);
        await settle(tester);
        final row = (await tester.runAsync(() => db.crdt.query(
            'SELECT rss_priority FROM app_preferences WHERE id = ?1',
            ['app'])))!;
        expect(row.single['rss_priority'], contains('petrolina'));
        expect(tester.takeException(), isNull);
      });
    }
  }
}

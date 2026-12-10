import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/read_events_repository.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:dl_news/domain/search/search_providers.dart';
import 'package:dl_news/domain/stats/reading_stats.dart';
import 'package:dl_news/l10n/gen/app_localizations.dart';
import 'package:dl_news/ui/screens/stats/stats_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mostra totais e fonte mais lida', (tester) async {
    final db = await tester.runAsync(() async {
      final db = await LocalIndexDatabase.openInMemory();
      await ReadEventsRepository(db).record(ReadEvent(
        source: SearchSource.rss,
        itemId: 'a',
        label: 'G1 Tecnologia',
        startedAt: DateTime.now(),
        duration: const Duration(minutes: 5),
      ));
      return db;
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [localIndexDatabaseProvider.overrideWithValue(db)],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StatsScreen(),
      ),
    ));
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.text('G1 Tecnologia'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('estado vazio', (tester) async {
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(
        locale: Locale('pt'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StatsScreen(),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Ainda sem leituras'), findsOneWidget);
  });
}

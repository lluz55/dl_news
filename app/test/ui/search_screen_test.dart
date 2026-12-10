import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/local/search_index_repository.dart';
import 'package:dl_news/domain/search/search_hit.dart';
import 'package:dl_news/domain/search/search_providers.dart';
import 'package:dl_news/l10n/gen/app_localizations.dart';
import 'package:dl_news/ui/screens/search/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('busca mostra resultados do índice', (tester) async {
    final index = await tester.runAsync(() async {
      final db = await LocalIndexDatabase.openInMemory();
      await SearchIndexRepository(db).upsert(const [
        SearchDoc(source: SearchSource.hn, itemId: '1', title: 'Rust news'),
      ]);
      return db;
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [localIndexDatabaseProvider.overrideWithValue(index)],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SearchScreen(),
      ),
    ));
    expect(find.text('Type to search news already loaded on this device.'),
        findsOneWidget);
    await tester.enterText(find.byType(TextField), 'rust');
    await tester.pump(const Duration(milliseconds: 300));
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.text('Rust news'), findsOneWidget);
  });
}

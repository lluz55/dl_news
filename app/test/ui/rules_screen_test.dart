import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/l10n/gen/app_localizations.dart';
import 'package:dl_news/ui/screens/rules/rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('lista vazia e criação de regra', (tester) async {
    final db = await tester.runAsync(AppDatabase.openInMemory);
    addTearDown(() => db!.close());
    await tester.pumpWidget(ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db!)],
      child: const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RulesScreen(),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('No rules yet'), findsOneWidget);
    await tester.tap(find.text('New rule'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'crypto');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('crypto'), findsOneWidget);
  });
}

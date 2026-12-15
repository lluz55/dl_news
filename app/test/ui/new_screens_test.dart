import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/local_index_database.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/domain/llm/llm_models.dart';
import 'package:dl_news/domain/llm/llm_providers.dart';
import 'package:dl_news/domain/search/search_providers.dart';
import 'package:dl_news/ui/screens/ai/ai_settings_screen.dart';
import 'package:dl_news/ui/screens/ai/digest_screen.dart';
import 'package:dl_news/ui/screens/collections/collections_ui.dart';
import 'package:dl_news/ui/screens/feeds/feeds_screen.dart';
import 'package:dl_news/ui/screens/offline/offline_screen.dart';
import 'package:dl_news/ui/screens/tts/tts_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_screen.dart';

class _FakeKeys implements LlmKeyStore {
  String? key;
  @override
  Future<String?> read() async => key;
  @override
  Future<void> write(String? k) async => key = k;
}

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
      llmKeyStoreProvider.overrideWithValue(_FakeKeys()),
    ];
  });
  tearDown(() async {
    await db.close();
    await index.close();
  });

  // Cada tela nova: compact/medium/expanded, light/dark, pt/en sem exceções.
  final screens = <String, Widget Function()>{
    'feeds': () => const FeedsScreen(),
    'ai': () => const AiSettingsScreen(),
    'offline': () => const OfflineScreen(),
    'digest': () => const DigestScreen(),
    'collections': () => const CollectionsScreen(),
    'tts': () => const TtsSettingsScreen(),
  };

  for (final entry in screens.entries) {
    for (final size in [compactSize, mediumSize, expandedSize]) {
      for (final dark in [false, true]) {
        testWidgets(
            '${entry.key} ${size.width.toInt()}px ${dark ? 'dark' : 'light'}',
            (tester) async {
          await pumpScreen(tester, entry.value(),
              overrides: overrides,
              size: size,
              dark: dark,
              locale: dark ? const Locale('pt') : const Locale('en'));
          await tester.pump(const Duration(milliseconds: 100));
          // Deixa as consultas iniciais ao banco terminarem antes do close.
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsOneWidget);
        });
      }
    }
  }

  testWidgets('feeds: adicionar feed por URL aparece na lista', (tester) async {
    await pumpScreen(tester, const FeedsScreen(), overrides: overrides);
    expect(find.textContaining('No custom feeds'), findsOneWidget);
    await tester.tap(find.text('Add feed'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextFormField).first, 'https://blog.example.com/feed');
    await tester.tap(find.text('Save'));
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('blog.example.com'), findsOneWidget);
  });

  testWidgets('ai: ligar exige aceitar o aviso de privacidade', (tester) async {
    await pumpScreen(tester, const AiSettingsScreen(), overrides: overrides);
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Privacy notice'), findsOneWidget);
    await tester.tap(find.text('I understand and accept'));
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    final s = (await tester.runAsync(() => db.crdt.query(
        'SELECT llm_enabled, llm_privacy_ack FROM app_preferences WHERE id = ?1',
        ['app'])))!;
    expect(s.single['llm_enabled'], 1);
    expect(s.single['llm_privacy_ack'], 1);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/domain/rss/rss_providers.dart';
import 'package:dl_news/data/remote/hn_api_client.dart';
import 'package:dl_news/domain/feed_source_settings.dart';
import 'package:dl_news/domain/hn/hn_providers.dart';
import 'package:dl_news/main.dart';
import 'package:dl_news/ui/onboarding_notifier.dart';

/// Cobre o requisito de UX em celular/tablet/desktop do SPEC §9: a shell de
/// navegação deve mostrar o widget certo em cada um dos três breakpoints.
void main() {
  late AppDatabase database;

  setUp(() async {
    database = await AppDatabase.openInMemory();
    onboardingNotifier.value = true;
  });

  tearDown(() => database.close());

  /// Não usar `pumpAndSettle()` aqui: o corpo da tela (`StoriesScreen`)
  /// mostra um `CircularProgressIndicator` enquanto `topStoryIdsProvider`
  /// não emite o primeiro valor — é uma animação indeterminada (ticker que
  /// nunca para sozinho), então `pumpAndSettle()` trava indefinidamente
  /// enquanto o loading está de pé. Não é um deadlock do app: a shell de
  /// navegação (o que este teste verifica) já está montada e estável bem
  /// antes disso, então alguns `pump()` com frames explícitos bastam.
  Future<void> pumpAtSize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          // Nunca bater na rede real num teste de widget — devolve uma
          // lista de top stories vazia, o suficiente para este teste (só
          // verifica a shell de navegação, não o conteúdo).
          hnApiClientProvider.overrideWithValue(
            HnApiClient(
              client: MockClient((request) async => http.Response('[]', 200)),
            ),
          ),
          feedSourceSettingsProvider.overrideWith(
            (ref) => Stream.value(FeedSourceSettings.defaults),
          ),
          // O agendador RSS arma um Timer real (próximo horário) — deixa o
          // teste com "Timer pendente"; aqui só a shell de navegação importa.
          rssScheduleProvider.overrideWith((ref) => const Stream.empty()),
        ],
        child: const App(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('compact (celular) mostra NavigationBar', (tester) async {
    await pumpAtSize(tester, const Size(400, 800));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationDrawer), findsNothing);
  });

  testWidgets('medium (tablet) mostra NavigationRail', (tester) async {
    await pumpAtSize(tester, const Size(700, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(NavigationDrawer), findsNothing);
  });

  testWidgets('expanded (desktop) mostra NavigationDrawer', (tester) async {
    await pumpAtSize(tester, const Size(1000, 800));
    expect(find.byType(NavigationDrawer), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
  });
}

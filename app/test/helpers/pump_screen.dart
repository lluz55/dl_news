import 'package:dl_news/l10n/gen/app_localizations.dart';
import 'package:dl_news/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Breakpoints do app (compact/medium/expanded) para os widget tests.
const compactSize = Size(400, 800);
const mediumSize = Size(800, 1000);
const expandedSize = Size(1280, 800);

/// Monta [home] com tema do app, i18n e tamanho de tela controlados.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget home, {
  List<Override> overrides = const [],
  Size size = compactSize,
  Locale locale = const Locale('en'),
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ));
  await tester.pump();
}

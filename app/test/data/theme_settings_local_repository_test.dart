import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/theme_settings_local_repository.dart';

void main() {
  late AppDatabase database;
  late ThemeSettingsLocalRepository repository;

  setUp(() async {
    database = await AppDatabase.openInMemory();
    repository = ThemeSettingsLocalRepository(database);
  });

  tearDown(() => database.close());

  test('sem preferências salvas, usa os padrões', () async {
    final settings = await repository.watchThemeSettings().first;
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.seedColor, isNull);
    expect(settings.useDynamicColor, isTrue);
  });

  test('setThemeMode grava e watchThemeSettings reflete a mudança', () async {
    await repository.setThemeMode(ThemeMode.dark);
    final settings = await repository.watchThemeSettings().first;
    expect(settings.themeMode, ThemeMode.dark);
  });

  test('setSeedColor grava a cor e null volta ao padrão', () async {
    // Compara por ARGB, não pelo objeto `Color`: `Colors.indigo` é uma
    // `MaterialColor`, mas o valor lido de volta do banco é reconstruído
    // como `Color` puro (mesmo ARGB, `ColorSwatch.==` nunca aceita isso).
    await repository.setSeedColor(Colors.indigo);
    expect(
      (await repository.watchThemeSettings().first).seedColor?.toARGB32(),
      Colors.indigo.toARGB32(),
    );

    await repository.setSeedColor(null);
    expect((await repository.watchThemeSettings().first).seedColor, isNull);
  });

  test('cada setter só toca a própria coluna (não reseta as demais)', () async {
    await repository.setThemeMode(ThemeMode.light);
    await repository.setSeedColor(Colors.green);
    await repository.setUseDynamicColor(false);

    final settings = await repository.watchThemeSettings().first;
    expect(settings.themeMode, ThemeMode.light);
    expect(settings.seedColor?.toARGB32(), Colors.green.toARGB32());
    expect(settings.useDynamicColor, isFalse);
  });

  test('setUseTrueDark grava e reflete a mudança', () async {
    await repository.setUseTrueDark(true);
    final settings = await repository.watchThemeSettings().first;
    expect(settings.useTrueDark, isTrue);
  });

  test('setUseHighContrast grava e reflete a mudança', () async {
    await repository.setUseHighContrast(true);
    final settings = await repository.watchThemeSettings().first;
    expect(settings.useHighContrast, isTrue);
  });

  test('useHighContrast default é false', () async {
    final settings = await repository.watchThemeSettings().first;
    expect(settings.useHighContrast, isFalse);
  });
}

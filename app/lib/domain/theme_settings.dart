import 'package:flutter/material.dart';

/// Preferências de aparência do usuário (SPEC §9.1): modo de tema, seed
/// color escolhida (`null` = usa `AppTheme.defaultSeedColor`) e se o app
/// deve preferir a paleta dinâmica do SO (Material You) quando disponível.
/// Sincroniza entre os dispositivos do usuário via o mesmo store CRDT local
/// (ver knowledge/concepts/architecture.md) — mesmo tratamento de
/// [RelaySettingsRepository].
class ThemeSettings {
  const ThemeSettings({
    required this.themeMode,
    required this.seedColor,
    required this.useDynamicColor,
    required this.useTrueDark,
    required this.useHighContrast,
  });

  static const defaults = ThemeSettings(
    themeMode: ThemeMode.system,
    seedColor: null,
    useDynamicColor: true,
    useTrueDark: false,
    useHighContrast: false,
  );

  final ThemeMode themeMode;
  final Color? seedColor;
  final bool useDynamicColor;

  /// Quando ativo e o tema é escuro, usa fundo preto puro (#000) em vez
  /// do tom de superfície escuro padrão do M3 — OLED-friendly.
  final bool useTrueDark;

  /// Quando ativo, usa o tema high-contrast (WCAG AAA) — aumenta contraste,
  /// espessura de bordas e peso de fonte. Funciona em light e dark.
  final bool useHighContrast;

  ThemeSettings copyWith({
    ThemeMode? themeMode,
    Color? Function()? seedColor,
    bool? useDynamicColor,
    bool? useTrueDark,
    bool? useHighContrast,
  }) =>
      ThemeSettings(
        themeMode: themeMode ?? this.themeMode,
        seedColor: seedColor != null ? seedColor() : this.seedColor,
        useDynamicColor: useDynamicColor ?? this.useDynamicColor,
        useTrueDark: useTrueDark ?? this.useTrueDark,
        useHighContrast: useHighContrast ?? this.useHighContrast,
      );
}

abstract class ThemeSettingsRepository {
  /// Emite as preferências atuais sempre que mudarem — inclusive quando a
  /// mudança vem de outro dispositivo via sync.
  Stream<ThemeSettings> watchThemeSettings();

  Future<void> setThemeMode(ThemeMode mode);

  /// `null` volta a usar `AppTheme.defaultSeedColor`.
  Future<void> setSeedColor(Color? color);

  Future<void> setUseDynamicColor(bool value);

  Future<void> setUseTrueDark(bool value);

  Future<void> setUseHighContrast(bool value);
}

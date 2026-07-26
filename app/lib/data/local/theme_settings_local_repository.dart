import 'package:flutter/material.dart';

import '../../domain/theme_settings.dart';
import 'app_database.dart';

const _preferencesRowId = 'app';

/// Implementação do [ThemeSettingsRepository] sobre o store local CRDT
/// (`AppDatabase`) — mesmo tratamento de [RelaySettingsLocalRepository]:
/// única camada que sabe falar SQL para esta configuração.
class ThemeSettingsLocalRepository implements ThemeSettingsRepository {
  ThemeSettingsLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<ThemeSettings> watchThemeSettings() {
    return _db.crdt
        .watch(
      'SELECT theme_mode, seed_color, use_dynamic_color, use_true_dark, '
      'use_high_contrast '
      'FROM app_preferences WHERE id = ?1',
      () => [_preferencesRowId],
    )
        .map((rows) {
      if (rows.isEmpty) return ThemeSettings.defaults;
      final row = rows.single;
      return ThemeSettings(
        themeMode: ThemeMode.values.firstWhere(
          (mode) => mode.name == row['theme_mode'],
          orElse: () => ThemeMode.system,
        ),
        seedColor:
            row['seed_color'] == null ? null : Color(row['seed_color'] as int),
        useDynamicColor: (row['use_dynamic_color'] as int) != 0,
        useTrueDark: (row['use_true_dark'] as int?) != 0,
        useHighContrast: (row['use_high_contrast'] as int?) != 0,
      );
    });
  }

  @override
  Future<void> setThemeMode(ThemeMode mode) => _upsert('theme_mode', mode.name);

  @override
  Future<void> setSeedColor(Color? color) =>
      _upsert('seed_color', color?.toARGB32());

  @override
  Future<void> setUseDynamicColor(bool value) =>
      _upsert('use_dynamic_color', value ? 1 : 0);

  @override
  Future<void> setUseTrueDark(bool value) =>
      _upsert('use_true_dark', value ? 1 : 0);

  @override
  Future<void> setUseHighContrast(bool value) =>
      _upsert('use_high_contrast', value ? 1 : 0);

  /// Cada chamada só toca a própria coluna — as demais ficam com o
  /// `DEFAULT` da tabela na primeira inserção, ou com o valor já gravado
  /// numa atualização (`excluded.<col>` só se aplica à coluna do conflito).
  Future<void> _upsert(String column, Object? value) {
    return _db.crdt.execute(
      '''
      INSERT INTO app_preferences (id, $column) VALUES (?1, ?2)
      ON CONFLICT(id) DO UPDATE SET $column = excluded.$column
      ''',
      [_preferencesRowId, value],
    );
  }
}

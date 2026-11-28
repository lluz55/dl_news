import '../../domain/reader_settings.dart';
import 'app_database.dart';

const _preferencesRowId = 'app';

/// Implementação do [ReaderSettingsRepository] sobre o store local CRDT
/// (`AppDatabase`) — segue o padrão de [ThemeSettingsLocalRepository].
class ReaderSettingsLocalRepository implements ReaderSettingsRepository {
  ReaderSettingsLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<ReaderSettings> watchReaderSettings() {
    return _db.crdt
        .watch(
      'SELECT reader_font_size, reader_mono_font '
      'FROM app_preferences WHERE id = ?1',
      () => [_preferencesRowId],
    )
        .map((rows) {
      if (rows.isEmpty) return ReaderSettings.defaults;
      final row = rows.single;
      return ReaderSettings(
        fontSize: (row['reader_font_size'] as num?)?.toDouble() ??
            ReaderSettings.defaults.fontSize,
        useMonoFont: (row['reader_mono_font'] as int?) != 0,
      );
    });
  }

  @override
  Future<void> setFontSize(double size) => _upsert('reader_font_size', size);

  @override
  Future<void> setUseMonoFont(bool value) =>
      _upsert('reader_mono_font', value ? 1 : 0);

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

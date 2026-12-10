import '../../domain/tts/tts_settings.dart';
import 'app_database.dart';

const _rowId = 'app';

class TtsSettingsLocalRepository implements TtsSettingsRepository {
  TtsSettingsLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<TtsSettings> watchSettings() => _db.crdt
          .watch(
        'SELECT tts_engine, tts_voice, tts_speed, tts_kokoro_ack '
        'FROM app_preferences WHERE id = ?1',
        () => [_rowId],
      )
          .map((rows) {
        if (rows.isEmpty) return TtsSettings.defaults;
        final r = rows.single;
        return TtsSettings(
          engine: r['tts_engine'] == 'kokoro'
              ? TtsEngineKind.kokoro
              : TtsEngineKind.system,
          voiceSid: (r['tts_voice'] as int?) ?? TtsSettings.defaults.voiceSid,
          speed: ((r['tts_speed'] as num?) ?? 1.0).toDouble(),
          kokoroAck: (r['tts_kokoro_ack'] as int?) == 1,
        );
      });

  @override
  Future<void> save(TtsSettings s) => _db.crdt.execute(
        '''
        INSERT INTO app_preferences
          (id, tts_engine, tts_voice, tts_speed, tts_kokoro_ack)
        VALUES (?1, ?2, ?3, ?4, ?5)
        ON CONFLICT(id) DO UPDATE SET
          tts_engine = excluded.tts_engine,
          tts_voice = excluded.tts_voice,
          tts_speed = excluded.tts_speed,
          tts_kokoro_ack = excluded.tts_kokoro_ack
        ''',
        [
          _rowId,
          s.engine.name,
          s.voiceSid,
          s.speed.clamp(TtsSettings.minSpeed, TtsSettings.maxSpeed),
          s.kokoroAck ? 1 : 0,
        ],
      );
}

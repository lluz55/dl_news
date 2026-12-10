import '../../domain/llm/llm_models.dart';
import 'app_database.dart';

const _rowId = 'app';

/// Config do resumo por IA em `app_preferences` (sincroniza como as demais
/// prefs). **Sem a chave de API** — ver `LlmKeyStore`.
class LlmSettingsLocalRepository implements LlmSettingsRepository {
  LlmSettingsLocalRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<LlmSettings> watchSettings() => _db.crdt
          .watch(
        'SELECT llm_enabled, llm_privacy_ack, llm_base_url, llm_model, '
        'llm_interests, llm_items_per_edition, llm_digest_auto '
        'FROM app_preferences WHERE id = ?1',
        () => [_rowId],
      )
          .map((rows) {
        if (rows.isEmpty) return LlmSettings.defaults;
        final r = rows.single;
        const d = LlmSettings.defaults;
        return LlmSettings(
          enabled: (r['llm_enabled'] as int?) == 1,
          privacyAcknowledged: (r['llm_privacy_ack'] as int?) == 1,
          baseUrl: (r['llm_base_url'] as String?) ?? d.baseUrl,
          model: (r['llm_model'] as String?) ?? d.model,
          interests: (r['llm_interests'] as String?) ?? '',
          itemsPerEdition:
              (r['llm_items_per_edition'] as int?) ?? d.itemsPerEdition,
          digestAuto: (r['llm_digest_auto'] as int?) == 1,
        );
      });

  @override
  Future<void> save(LlmSettings s) => _db.crdt.execute(
        '''
        INSERT INTO app_preferences (id, llm_enabled, llm_privacy_ack,
          llm_base_url, llm_model, llm_interests, llm_items_per_edition,
          llm_digest_auto)
        VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
        ON CONFLICT(id) DO UPDATE SET
          llm_enabled = excluded.llm_enabled,
          llm_privacy_ack = excluded.llm_privacy_ack,
          llm_base_url = excluded.llm_base_url,
          llm_model = excluded.llm_model,
          llm_interests = excluded.llm_interests,
          llm_items_per_edition = excluded.llm_items_per_edition,
          llm_digest_auto = excluded.llm_digest_auto
        ''',
        [
          _rowId,
          s.enabled ? 1 : 0,
          s.privacyAcknowledged ? 1 : 0,
          s.baseUrl.trim(),
          s.model.trim(),
          s.interests,
          s.itemsPerEdition.clamp(LlmSettings.minItems, LlmSettings.maxItems),
          s.digestAuto ? 1 : 0,
        ],
      );
}

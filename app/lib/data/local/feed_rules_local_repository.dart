import '../../domain/rules/feed_rule.dart';
import '../../domain/search/search_hit.dart';
import 'app_database.dart';

/// Regras de filtro do usuário (`feed_rules`, schema v9) — sincronizam pelo
/// store CRDT como o resto das preferências.
class FeedRulesLocalRepository {
  FeedRulesLocalRepository(this._db);

  final AppDatabase _db;

  static FeedRule _fromRow(Map<String, Object?> r) => FeedRule(
        id: r['id']! as String,
        kind: FeedRuleKind.values.firstWhere(
          (k) => k.name == r['kind'],
          orElse: () => FeedRuleKind.mute,
        ),
        source: r['source'] == null
            ? null
            : SearchSource.values.asNameMap()[r['source']],
        pattern: r['pattern']! as String,
        enabled: (r['enabled'] as int? ?? 1) == 1,
      );

  Stream<List<FeedRule>> watchRules() => _db.crdt
      .watch(
        'SELECT id, kind, source, pattern, enabled FROM feed_rules '
        'WHERE is_deleted = 0 ORDER BY created_at, id',
      )
      .map((rows) => rows.map(_fromRow).toList(growable: false));

  Future<void> upsert(FeedRule rule) => _db.crdt.execute(
        '''
        INSERT INTO feed_rules (id, kind, source, pattern, enabled, created_at)
        VALUES (?1, ?2, ?3, ?4, ?5, ?6)
        ON CONFLICT(id) DO UPDATE SET
          kind = excluded.kind, source = excluded.source,
          pattern = excluded.pattern, enabled = excluded.enabled
        ''',
        [
          rule.id,
          rule.kind.name,
          rule.source?.name,
          rule.pattern,
          rule.enabled ? 1 : 0,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );

  Future<void> setEnabled(String id, bool enabled) => _db.crdt.execute(
        'UPDATE feed_rules SET enabled = ?2 WHERE id = ?1',
        [id, enabled ? 1 : 0],
      );

  Future<void> delete(String id) =>
      _db.crdt.execute('DELETE FROM feed_rules WHERE id = ?1', [id]);
}

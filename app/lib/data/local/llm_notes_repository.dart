import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;

import '../../domain/llm/llm_models.dart';
import '../../domain/search/search_hit.dart';
import 'local_index_database.dart';

class Briefing {
  const Briefing({
    required this.id,
    required this.kind,
    required this.editionAt,
    required this.text,
    this.model,
  });

  final int id;

  /// `morning`, `evening`, `daily` ou `weekly`.
  final String kind;
  final DateTime editionAt;
  final String text;
  final String? model;
}

/// Notas da LLM e briefings (banco local-only; recalculados por aparelho).
class LlmNotesRepository {
  LlmNotesRepository(this._index);

  final LocalIndexDatabase _index;

  Future<void> saveNotes(
    SearchSource source,
    List<LlmItemNote> notes,
    String model,
  ) async {
    if (notes.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _index.db.transaction((txn) async {
      for (final n in notes) {
        await txn.insert(
          'llm_notes',
          {
            'source': source.name,
            'item_id': n.id,
            'score': n.score,
            'summary': n.summary,
            'model': model,
            'created_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> saveSummary(
    SearchSource source,
    String itemId,
    String summary,
    String model,
  ) async {
    final existing = await note(source, itemId);
    await _index.db.insert(
      'llm_notes',
      {
        'source': source.name,
        'item_id': itemId,
        'score': existing?.score,
        'summary': summary,
        'model': model,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<LlmItemNote?> note(SearchSource source, String itemId) async {
    final rows = await _index.db.query(
      'llm_notes',
      where: 'source = ? AND item_id = ?',
      whereArgs: [source.name, itemId],
    );
    if (rows.isEmpty) return null;
    return LlmItemNote(
      id: itemId,
      score: (rows.first['score'] as int?) ?? 0,
      summary: rows.first['summary'] as String?,
    );
  }

  /// id → score das notas de [source] (ordenação "Relevantes").
  Future<Map<String, int>> scores(SearchSource source) async {
    final rows = await _index.db.query(
      'llm_notes',
      columns: ['item_id', 'score'],
      where: 'source = ? AND score IS NOT NULL',
      whereArgs: [source.name],
    );
    return {for (final r in rows) r['item_id']! as String: r['score']! as int};
  }

  Future<void> saveBriefing(Briefing b) => _index.db.insert('briefings', {
        'kind': b.kind,
        'edition_at': b.editionAt.millisecondsSinceEpoch,
        'text': b.text,
        'model': b.model,
      });

  Future<Briefing?> latestBriefing({String? kind}) async {
    final rows = await _index.db.query(
      'briefings',
      where: kind == null ? null : 'kind = ?',
      whereArgs: kind == null ? null : [kind],
      orderBy: 'edition_at DESC, id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  Future<List<Briefing>> briefings({int limit = 30}) async {
    final rows = await _index.db.query(
      'briefings',
      orderBy: 'edition_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  static Briefing _fromRow(Map<String, Object?> r) => Briefing(
        id: r['id']! as int,
        kind: r['kind']! as String,
        editionAt: DateTime.fromMillisecondsSinceEpoch(r['edition_at']! as int),
        text: r['text']! as String,
        model: r['model'] as String?,
      );

  Future<void> clearAll() async {
    await _index.db.delete('llm_notes');
    await _index.db.delete('briefings');
  }
}

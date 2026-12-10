import 'package:flutter/foundation.dart' show compute;

import '../../domain/rank/rank_model.dart';
import 'local_index_database.dart';

typedef _Example = ({List<String> features, bool positive});
typedef _Trained = ({
  Map<String, double> pos,
  Map<String, double> neg,
  int positives,
  int negatives,
});

/// Treino em isolate (SPEC §11): só tipos simples cruzam a fronteira.
_Trained _trainJob(List<_Example> examples) {
  final m = RankModel.train([
    for (final e in examples)
      (features: e.features.toSet(), positive: e.positive),
  ]);
  return (
    pos: m.posWeights,
    neg: m.negWeights,
    positives: m.positives,
    negatives: m.negatives,
  );
}

/// Pesos do ranking pessoal (`rank_weights`, banco local-only: nunca saem do
/// aparelho). O modelo é reconstruído do zero a partir dos sinais: positivos
/// = salvos/favoritos/leituras ≥ [minReadMs]; negativos = itens antigos vistos
/// e nunca lidos/salvos.
class RankRepository {
  RankRepository(this._index);

  final LocalIndexDatabase _index;

  static const minReadMs = 20000;

  Future<RankModel> load() async {
    final rows = await _index.db.query('rank_weights');
    final pos = <String, double>{}, neg = <String, double>{};
    for (final r in rows) {
      final t = r['token']! as String;
      pos[t] = (r['pos']! as num).toDouble();
      neg[t] = (r['neg']! as num).toDouble();
    }
    final meta = await _index.db.query('rank_trained');
    var p = 0, n = 0;
    for (final r in meta) {
      (r['label']! as int) == 1 ? p++ : n++;
    }
    return RankModel(pos: pos, neg: neg, positives: p, negatives: n);
  }

  static List<String> _features(Map<String, Object?> r) {
    final label = (r['label'] as String?)?.isNotEmpty == true
        ? r['label']! as String
        : r['source']! as String;
    return rankFeatures(r['title']! as String, label).toList();
  }

  /// Retreina. [explicitPositiveKeys] = `"source|itemId"` salvos/favoritos
  /// (vêm do store CRDT). Retorna o modelo novo.
  Future<RankModel> retrain({
    Set<String> explicitPositiveKeys = const {},
    DateTime? now,
  }) async {
    final today = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final all = await _index.db.query('item_links');
    final readRows = await _index.db.rawQuery(
      'SELECT source, item_id, SUM(duration_ms) AS ms FROM read_events '
      'GROUP BY source, item_id',
    );
    final readKeys = {
      for (final r in readRows) '${r['source']}|${r['item_id']}'
    };
    final longReads = {
      for (final r in readRows)
        if ((r['ms'] as int? ?? 0) >= minReadMs)
          '${r['source']}|${r['item_id']}',
    };
    final positiveKeys = {...explicitPositiveKeys, ...longReads};

    final examples = <_Example>[];
    var negatives = 0;
    for (final r in all) {
      final key = '${r['source']}|${r['item_id']}';
      if (positiveKeys.contains(key)) {
        examples.add((features: _features(r), positive: true));
      }
    }
    final maxNeg = (examples.length * 3).clamp(50, 600);
    for (final r in all) {
      if (negatives >= maxNeg) break;
      final key = '${r['source']}|${r['item_id']}';
      if (positiveKeys.contains(key) || readKeys.contains(key)) continue;
      if ((r['day']! as int) > today - 2) continue; // ainda "fresco"
      examples.add((features: _features(r), positive: false));
      negatives++;
    }

    final t = await compute(_trainJob, examples);
    await _index.db.transaction((txn) async {
      await txn.delete('rank_weights');
      await txn.delete('rank_trained');
      final tokens = {...t.pos.keys, ...t.neg.keys};
      for (final tok in tokens) {
        await txn.insert('rank_weights', {
          'token': tok,
          'pos': t.pos[tok] ?? 0,
          'neg': t.neg[tok] ?? 0,
        });
      }
      // Guarda só contagens por classe (linhas sintéticas) para `load()`.
      for (var i = 0; i < t.positives; i++) {
        await txn.insert(
            'rank_trained', {'source': 'p', 'item_id': '$i', 'label': 1});
      }
      for (var i = 0; i < t.negatives; i++) {
        await txn.insert(
            'rank_trained', {'source': 'n', 'item_id': '$i', 'label': 0});
      }
    });
    return RankModel(
      pos: t.pos,
      neg: t.neg,
      positives: t.positives,
      negatives: t.negatives,
    );
  }
}

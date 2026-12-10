import 'dart:math' as math;

import '../rank/rank_model.dart' show titleTokens;
import '../rules/feed_rule.dart' show FeedRuleEngine;

/// Termos candidatos de um documento (título pesa mais que o resumo).
Map<String, double> termFrequencies(String title, String? body) {
  final tf = <String, double>{};
  for (final t in titleTokens(title)) {
    tf[t] = (tf[t] ?? 0) + 3;
  }
  if (body != null) {
    final s = FeedRuleEngine.normalize(
            body.length > 600 ? body.substring(0, 600) : body)
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
    for (final t in titleTokens(s)) {
      tf[t] = (tf[t] ?? 0) + 1;
    }
  }
  return tf;
}

/// Tags automáticas por TF-IDF local: top [k] termos do documento ponderados
/// por raridade no corpus ([df] = em quantos docs cada termo aparece,
/// [docCount] = total de docs). Termos com ≥ 5 letras e não-numéricos.
List<String> autoTags(
  String title,
  String? body, {
  required Map<String, int> df,
  required int docCount,
  int k = 3,
}) {
  final tf = termFrequencies(title, body);
  final scored = <MapEntry<String, double>>[];
  for (final e in tf.entries) {
    final t = e.key;
    if (t.length < 5 || RegExp(r'^\d+$').hasMatch(t)) continue;
    final idf = math.log((docCount + 2) / ((df[t] ?? 0) + 1));
    scored.add(MapEntry(t, e.value * idf));
  }
  scored.sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in scored.take(k)) e.key];
}

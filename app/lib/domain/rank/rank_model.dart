import 'dart:math' as math;

import '../rules/feed_rule.dart' show FeedRuleEngine;

/// Palavras muito comuns (pt/en) que não ajudam a distinguir assuntos.
const stopwords = <String>{
  'de',
  'da',
  'do',
  'das',
  'dos',
  'em',
  'no',
  'na',
  'nos',
  'nas',
  'um',
  'uma',
  'uns',
  'umas',
  'para',
  'por',
  'com',
  'sem',
  'que',
  'como',
  'mais',
  'mas',
  'ao',
  'aos',
  'seu',
  'sua',
  'seus',
  'suas',
  'ele',
  'ela',
  'isso',
  'esta',
  'este',
  'essa',
  'esse',
  'ser',
  'foi',
  'sao',
  'tem',
  'apos',
  'sobre',
  'entre',
  'the',
  'and',
  'for',
  'with',
  'from',
  'this',
  'that',
  'are',
  'was',
  'were',
  'has',
  'have',
  'its',
  'new',
  'how',
  'why',
  'what',
  'who',
  'you',
  'your',
  'not',
  'but',
  'can',
  'will',
  'into',
  'over',
  'out',
  'about',
  'than',
  'show',
};

/// Tokens de um título: palavras ≥ 3 letras normalizadas, sem stopwords.
List<String> titleTokens(String title) {
  final s =
      FeedRuleEngine.normalize(title).replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  return [
    for (final t in s.split(RegExp(r'\s+')))
      if (t.length >= 3 && !stopwords.contains(t)) t,
  ];
}

/// Features de um item: tokens do título + `src:<fonte>`.
Set<String> rankFeatures(String title, String sourceLabel) => {
      ...titleTokens(title),
      'src:${FeedRuleEngine.normalize(sourceLabel)}',
    };

/// Naive Bayes de Bernoulli sobre [rankFeatures]. Pesos (contagens por
/// token em positivos/negativos) vivem só no banco local — nunca saem do
/// aparelho (roadmap #9).
class RankModel {
  RankModel({
    required Map<String, double> pos,
    required Map<String, double> neg,
    required this.positives,
    required this.negatives,
  })  : _pos = pos,
        _neg = neg;

  final Map<String, double> _pos;
  final Map<String, double> _neg;
  final int positives;
  final int negatives;

  /// Sem exemplos suficientes de ambas as classes, o modelo não opina.
  bool get isTrained => positives >= 3 && negatives >= 3;

  /// Treina do zero a partir de exemplos rotulados.
  static RankModel train(
      Iterable<({Set<String> features, bool positive})> examples) {
    final pos = <String, double>{}, neg = <String, double>{};
    var p = 0, n = 0;
    for (final e in examples) {
      final target = e.positive ? pos : neg;
      for (final f in e.features) {
        target[f] = (target[f] ?? 0) + 1;
      }
      e.positive ? p++ : n++;
    }
    return RankModel(pos: pos, neg: neg, positives: p, negatives: n);
  }

  Map<String, double> get posWeights => _pos;
  Map<String, double> get negWeights => _neg;

  /// 0–100 (50 = neutro). Laplace smoothing; prior por frequência das classes.
  int score(Set<String> features) {
    if (!isTrained) return 50;
    var logOdds = math.log((positives + 1) / (negatives + 1));
    for (final f in features) {
      final pf = ((_pos[f] ?? 0) + 1) / (positives + 2);
      final nf = ((_neg[f] ?? 0) + 1) / (negatives + 2);
      logOdds += math.log(pf / nf);
    }
    final p = 1 / (1 + math.exp(-logOdds.clamp(-30, 30)));
    return (p * 100).round();
  }
}

/// Combina a nota local com a da LLM (se houver): 60% LLM, 40% local.
int combineScores({required int local, int? llm}) =>
    llm == null ? local : (0.6 * llm + 0.4 * local).round();

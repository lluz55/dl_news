import '../search/search_hit.dart';

enum FeedRuleKind { mute, highlight, minScore }

/// Regra do usuário sobre o feed (SPEC roadmap #8). Sincroniza (preferência
/// do usuário). [source] `null` = todas as fontes.
class FeedRule {
  const FeedRule({
    required this.id,
    required this.kind,
    required this.pattern,
    this.source,
    this.enabled = true,
  });

  final String id;
  final FeedRuleKind kind;
  final SearchSource? source;

  /// mute/highlight: trecho do título (sem acento/caixa). minScore: inteiro.
  final String pattern;
  final bool enabled;

  FeedRule copyWith({bool? enabled}) => FeedRule(
        id: id,
        kind: kind,
        pattern: pattern,
        source: source,
        enabled: enabled ?? this.enabled,
      );
}

class RuleVerdict {
  const RuleVerdict({this.muted = false, this.highlighted = false});

  static const none = RuleVerdict();

  final bool muted;
  final bool highlighted;
}

/// Avaliação pura das regras — roda no domínio, nunca na UI.
class FeedRuleEngine {
  const FeedRuleEngine._();

  static const _fold = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };

  /// Minúsculas e sem diacríticos comuns do pt/es/fr.
  static String normalize(String s) {
    final lower = s.toLowerCase();
    final b = StringBuffer();
    for (final r in lower.runes) {
      final ch = String.fromCharCode(r);
      b.write(_fold[ch] ?? ch);
    }
    return b.toString();
  }

  /// [score] só existe para HN (pontos) e TabNews (tabcoins); regras
  /// `minScore` não se aplicam a itens sem score (null).
  static RuleVerdict evaluate(
    List<FeedRule> rules, {
    required SearchSource source,
    required String title,
    int? score,
  }) {
    if (rules.isEmpty) return RuleVerdict.none;
    final t = normalize(title);
    var muted = false;
    var highlighted = false;
    for (final r in rules) {
      if (!r.enabled || (r.source != null && r.source != source)) continue;
      switch (r.kind) {
        case FeedRuleKind.mute:
          if (r.pattern.trim().isNotEmpty &&
              t.contains(normalize(r.pattern.trim()))) {
            muted = true;
          }
        case FeedRuleKind.highlight:
          if (r.pattern.trim().isNotEmpty &&
              t.contains(normalize(r.pattern.trim()))) {
            highlighted = true;
          }
        case FeedRuleKind.minScore:
          final min = int.tryParse(r.pattern.trim());
          if (min != null && score != null && score < min) muted = true;
      }
    }
    return RuleVerdict(muted: muted, highlighted: highlighted);
  }

  /// Remove silenciados e põe destacados primeiro (ordem estável).
  static List<T> apply<T>(
    List<T> items,
    List<FeedRule> rules, {
    required SearchSource source,
    required String Function(T) title,
    int? Function(T)? score,
  }) {
    if (rules.isEmpty) return items;
    final hi = <T>[];
    final rest = <T>[];
    for (final i in items) {
      final v = evaluate(rules,
          source: source, title: title(i), score: score?.call(i));
      if (v.muted) continue;
      (v.highlighted ? hi : rest).add(i);
    }
    return [...hi, ...rest];
  }
}

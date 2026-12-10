import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/rules/feed_rule.dart';
import '../../domain/rules/rules_providers.dart';
import '../../domain/search/search_hit.dart';
import '../theme/app_spacing.dart';

/// Veredito das regras do usuário para um item (avaliação pura no domínio;
/// a UI só consome o resultado).
RuleVerdict watchRuleVerdict(
  WidgetRef ref,
  SearchSource source,
  String title, {
  int? score,
}) =>
    FeedRuleEngine.evaluate(
      ref.watch(feedRulesProvider).valueOrNull ?? const [],
      source: source,
      title: title,
      score: score,
    );

/// Borda de destaque (regra `highlight`); `null` mantém o shape do tema.
ShapeBorder? ruleHighlightShape(BuildContext context, bool highlighted) {
  if (!highlighted) return null;
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(context.spacing.radiusLarge),
    side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
  );
}

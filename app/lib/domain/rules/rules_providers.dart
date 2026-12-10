import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/feed_rules_local_repository.dart';
import '../../data/providers.dart';
import 'feed_rule.dart';

final feedRulesRepositoryProvider = Provider<FeedRulesLocalRepository>(
  (ref) => FeedRulesLocalRepository(ref.watch(appDatabaseProvider)),
);

final feedRulesProvider = StreamProvider<List<FeedRule>>(
  (ref) => ref.watch(feedRulesRepositoryProvider).watchRules(),
);

/// Regras já carregadas (vazio enquanto carrega) — para providers derivados.
List<FeedRule> watchRules(Ref ref) =>
    ref.watch(feedRulesProvider).valueOrNull ?? const [];

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'hn/hn_providers.dart';
import 'llm/llm_providers.dart';
import 'offline/offline_providers.dart';
import 'rss/rss_providers.dart';

/// Tarefas que rodam depois de cada agregação RSS, em ordem e sem nunca
/// propagar erro: prefetch offline dos salvos, retreino do ranking pessoal,
/// edição da LLM (notas + briefing) e digest automático. Mantido vivo em
/// `main` (`ref.read(postAggregationProvider)`).
final postAggregationProvider = Provider<void>((ref) {
  ref.listen<int>(aggregationTickProvider, (_, __) {
    unawaited(runPostAggregation(ref));
  });
});

Future<void> runPostAggregation(Ref ref) async {
  try {
    await ref.read(offlineCacheProvider)?.prefetchSaved();
  } catch (_) {}
  try {
    await retrainRanking(ref);
  } catch (_) {}
  await ref.read(llmEditionRunnerProvider).run();
  await ref.read(digestServiceProvider).maybeAutoGenerate();
}

/// Retreina o ranking pessoal: positivos = RSS salvos + favoritos (HN/
/// TabNews) + leituras longas (o repositório soma estas).
Future<void> retrainRanking(Ref ref) async {
  final repo = ref.read(rankRepositoryProvider);
  if (repo == null) return;
  final saved = await ref.read(rssArticleRepositoryProvider).watchSaved().first;
  final favs = await ref.read(favoriteIdsProvider.future);
  final keys = <String>{
    for (final s in saved) 'rss|${s.id}',
    for (final f in favs)
      if (f.startsWith('tn:')) 'tabnews|${f.substring(3)}' else 'hn|$f',
  };
  await repo.retrain(explicitPositiveKeys: keys);
  ref.invalidate(rankModelProvider);
}

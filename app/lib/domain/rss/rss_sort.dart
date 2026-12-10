import '../rank/rank_model.dart';
import 'rss_item.dart';

/// Ordenação da aba RSS: `recent` (padrão, cronológica), `relevant` (nota da
/// LLM, #6) ou `forYou` (ranking pessoal local #9, combinável com a LLM).
enum RssSort { recent, relevant, forYou }

/// Nota 0–100 de um item para ordenar/exibir; `null` se nenhuma fonte de nota
/// está disponível para o modo.
int? rssItemScore(
  RssItem item,
  RssSort sort, {
  Map<String, int> llmScores = const {},
  RankModel? model,
}) {
  final llm = llmScores[item.id];
  final local = (model != null && model.isTrained)
      ? model.score(rankFeatures(item.title, item.sourceName))
      : null;
  return switch (sort) {
    RssSort.recent => null,
    RssSort.relevant => llm,
    RssSort.forYou => local == null && llm == null
        ? null
        : combineScores(local: local ?? 50, llm: llm),
  };
}

/// Ordena estável: notas maiores primeiro; itens sem nota mantêm a ordem
/// cronológica original ao final. `recent` devolve a lista como veio.
List<RssItem> sortRssItems(
  List<RssItem> items,
  RssSort sort, {
  Map<String, int> llmScores = const {},
  RankModel? model,
}) {
  if (sort == RssSort.recent) return items;
  final scored = <(RssItem, int?, int)>[
    for (var i = 0; i < items.length; i++)
      (
        items[i],
        rssItemScore(items[i], sort, llmScores: llmScores, model: model),
        i
      ),
  ];
  scored.sort((a, b) {
    final sa = a.$2, sb = b.$2;
    if (sa == null && sb == null) return a.$3.compareTo(b.$3);
    if (sa == null) return 1;
    if (sb == null) return -1;
    final c = sb.compareTo(sa);
    return c != 0 ? c : a.$3.compareTo(b.$3);
  });
  return [for (final s in scored) s.$1];
}

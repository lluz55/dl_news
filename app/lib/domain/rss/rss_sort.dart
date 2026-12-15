import '../rank/rank_model.dart';
import '../rules/feed_rule.dart' show FeedRuleEngine;
import 'rss_category.dart';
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

/// Leva para o topo o que o usuário pediu para ver primeiro: palavras-chave,
/// depois as categorias na ordem escolhida. Estável. Com [byDay] a prioridade
/// vale dentro de cada dia (senão "Recentes" mostraria notícia velha na frente).
List<RssItem> prioritizeRssItems(
  List<RssItem> items, {
  List<RssCategory> categories = const [],
  List<String> keywords = const [],
  bool byDay = false,
}) {
  if (categories.isEmpty && keywords.isEmpty) return items;
  final words = [
    for (final k in keywords)
      if (k.trim().isNotEmpty) FeedRuleEngine.normalize(k.trim()),
  ];
  int rank(RssItem i) {
    final text = FeedRuleEngine.normalize('${i.title} ${i.summary ?? ''}');
    if (words.any(text.contains)) return 0;
    final c = categories.indexOf(i.category);
    return c < 0 ? categories.length + 1 : c + 1;
  }

  int day(RssItem i) {
    final d = i.publishedAt?.toLocal();
    return d == null ? 0 : d.year * 10000 + d.month * 100 + d.day;
  }

  final keyed = [
    for (var i = 0; i < items.length; i++)
      (
        item: items[i],
        day: byDay ? day(items[i]) : 0,
        rank: rank(items[i]),
        i: i
      ),
  ]..sort((a, b) {
      if (a.day != b.day) return b.day.compareTo(a.day);
      if (a.rank != b.rank) return a.rank.compareTo(b.rank);
      return a.i.compareTo(b.i);
    });
  return [for (final k in keyed) k.item];
}

import 'dart:async';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/rss_article_local_repository.dart';
import '../../data/local/rss_schedule_local_repository.dart';
import '../../data/local/rss_settings_local_repository.dart';
import '../../data/providers.dart';
import '../../data/remote/article_extractor.dart';
import '../../data/remote/article_images.dart';
import '../../data/remote/rss_api_client.dart';
import '../../data/remote/rss_parser.dart';
import '../dedupe/dedupe.dart';
import '../dedupe/dedupe_providers.dart';
import '../rules/feed_rule.dart';
import '../rules/rules_providers.dart';
import '../offline/offline_providers.dart';
import '../search/search_hit.dart';
import '../search/search_providers.dart';
import 'rss_category.dart';
import 'rss_item.dart';
import 'rss_schedule.dart';
import 'rss_sort.dart';
import 'rss_settings.dart';
import 'user_feed.dart';
import 'user_feed_providers.dart';

/// Incrementa a cada agregação concluída; tarefas pós-agregação (IA, ranking,
/// prefetch offline) escutam isto em `post_aggregation.dart`.
final aggregationTickProvider = StateProvider<int>((ref) => 0);

/// Ordenação escolhida na aba RSS (só em memória; padrão: recentes).
final rssSortProvider = StateProvider<RssSort>((ref) => RssSort.recent);

final rssApiClientProvider = Provider<RssApiClient>((ref) {
  final client = RssApiClient();
  ref.onDispose(client.close);
  return client;
});

final rssSettingsRepositoryProvider = Provider<RssSettingsRepository>(
  (ref) => RssSettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final rssSettingsProvider = StreamProvider<RssSettings>(
  (ref) => ref.watch(rssSettingsRepositoryProvider).watchSettings(),
);

final rssScheduleRepositoryProvider = Provider<RssScheduleRepository>(
  (ref) => RssScheduleLocalRepository(ref.watch(appDatabaseProvider)),
);

final rssScheduleProvider = StreamProvider<RssSchedule>(
  (ref) => ref.watch(rssScheduleRepositoryProvider).watchSchedule(),
);

final rssArticleRepositoryProvider = Provider<RssArticleLocalRepository>(
  (ref) => RssArticleLocalRepository(ref.watch(appDatabaseProvider)),
);

/// Máximo de itens por fonte guardados a cada agregação.
const rssItemsPerFeed = 20;

/// Itens não salvos mais velhos que isto são podados após cada agregação.
const rssRetention = Duration(days: 7);

List<RssCategory> _enabled(Ref ref) =>
    ref.watch(rssSettingsProvider).valueOrNull?.enabledCategories ??
    RssSettings.defaults.enabledCategories;

/// Aplica as regras do usuário (silenciar/destacar) e colapsa duplicatas
/// (mesma notícia em fontes diferentes) — no domínio, não na UI.
Stream<List<RssItem>> _withRules(Ref ref, Stream<List<RssItem>> items) {
  final rules = watchRules(ref);
  return items.asyncMap(
    (list) => collapseDuplicates(
      FeedRuleEngine.apply(
        list,
        rules,
        source: SearchSource.rss,
        title: (i) => i.title,
      ),
      (i) => DedupeItem(
        source: SearchSource.rss,
        id: i.link,
        title: i.title,
        url: i.link,
        day: (i.publishedAt ?? DateTime.now()).toUtc().millisecondsSinceEpoch ~/
            Duration.millisecondsPerDay,
      ),
    ),
  );
}

/// Filtro de temas da aba (só em memória); vazio = todos os habilitados.
final rssFilterProvider =
    StateProvider<Set<RssCategory>>((ref) => const <RssCategory>{});

/// Chave `categoria|fonte` das fontes desativadas/removidas — some da lista
/// sem apagar o que já está no store. Fontes homônimas ativas vencem.
Set<String> hiddenSources(RssSettings settings, List<UserFeed> userFeeds) {
  String key(RssFeed f) => '${f.category.name}|${f.sourceName}';
  final all = [
    for (final f in rssFeeds) (feed: f, on: settings.isFeedActive(f.url)),
    for (final u in userFeeds) (feed: u.toRssFeed(), on: u.enabled),
  ];
  return {
    for (final f in all)
      if (!f.on) key(f.feed),
  }.difference({
    for (final f in all)
      if (f.on) key(f.feed),
  });
}

/// Itens agregados das categorias habilitadas e filtradas — lidos do store
/// local, nunca da rede.
final rssItemsProvider = StreamProvider<List<RssItem>>((ref) {
  final enabled = _enabled(ref);
  final filter = ref.watch(rssFilterProvider);
  final selected = [
    for (final c in enabled)
      if (filter.contains(c)) c,
  ];
  final hidden = hiddenSources(
    ref.watch(rssSettingsProvider).valueOrNull ?? RssSettings.defaults,
    ref.watch(userFeedsProvider).valueOrNull ?? const [],
  );
  final items = ref
      .watch(rssArticleRepositoryProvider)
      .watchItems(selected.isEmpty ? enabled : selected)
      .map((list) => [
            for (final i in list)
              if (!hidden.contains('${i.category.name}|${i.sourceName}')) i,
          ]);
  return _withRules(ref, items);
});

final rssSavedItemsProvider = StreamProvider<List<RssItem>>(
  (ref) => ref.watch(rssArticleRepositoryProvider).watchSaved(),
);

final rssItemProvider = StreamProvider.family<RssItem?, String>(
  (ref, id) => ref.watch(rssArticleRepositoryProvider).watchItem(id),
);

/// Documento de busca de um item RSS (título + resumo + texto extraído).
SearchDoc rssSearchDoc(RssItem i) => SearchDoc(
      source: SearchSource.rss,
      itemId: i.link,
      title: i.title,
      body: [i.summary, i.content].whereType<String>().join('\n'),
      url: i.link,
      publishedAt: i.publishedAt,
      label: i.sourceName,
    );

class RssAllFeedsFailed implements Exception {
  const RssAllFeedsFailed();

  @override
  String toString() => 'Nenhuma fonte RSS respondeu';
}

/// Busca todas as fontes das categorias habilitadas e grava no store local.
/// Falha numa fonte é isolada; só lança [RssAllFeedsFailed] se todas falharem.
class RssAggregator {
  RssAggregator(this._ref);

  final Ref _ref;
  Future<int>? _running;

  bool get isRunning => _running != null;

  /// Execuções concorrentes (timer + pull-to-refresh) compartilham a mesma.
  Future<int> run() => _running ??= _run().whenComplete(() => _running = null);

  Future<int> _run() async {
    final settings = await _ref.read(rssSettingsProvider.future);
    final userFeeds = await _ref.read(userFeedsProvider.future);
    final feeds = [
      for (final f in rssFeeds)
        if (settings.isFeedActive(f.url)) f,
      for (final u in userFeeds)
        if (u.enabled) u.toRssFeed(),
    ].where((f) => settings.isEnabled(f.category)).toList(growable: false);
    final client = _ref.read(rssApiClientProvider);
    final repo = _ref.read(rssArticleRepositoryProvider);

    var failures = 0;
    final results = await Future.wait(feeds.map((feed) async {
      try {
        final xml = await client.fetch(feed.url);
        final items = await compute(
          RssParserJob.parse,
          RssParserJob(
            xml: xml,
            category: feed.category,
            sourceName: feed.sourceName,
          ),
        );
        return items.take(rssItemsPerFeed).toList();
      } catch (_) {
        failures++;
        return const <RssItem>[];
      }
    }));

    if (feeds.isNotEmpty && failures == feeds.length) {
      throw const RssAllFeedsFailed();
    }
    final now = DateTime.now();
    final merged = [for (final r in results) ...r];
    await repo.upsertAll(merged, now);
    await repo.pruneUnsaved(now.subtract(rssRetention));
    final indexer = _ref.read(searchIndexerProvider);
    await indexer.index([for (final i in merged) rssSearchDoc(i)]);
    await indexer.reconcileRss(await repo.allIds());
    await _ref.read(rssScheduleRepositoryProvider).setLastAggregation(now);
    _ref.read(aggregationTickProvider.notifier).state++;
    unawaited(_fillImages());
    return merged.length;
  }

  /// Feeds sem capa (vários portais locais): busca o `og:image` da matéria em
  /// segundo plano. Google News fica de fora (a imagem seria o logo dele).
  Future<void> _fillImages({int limit = 40, int parallel = 4}) async {
    try {
      final repo = _ref.read(rssArticleRepositoryProvider);
      final client = _ref.read(rssApiClientProvider);
      final ids = await repo.idsWithoutImage(limit);
      for (var i = 0; i < ids.length; i += parallel) {
        await Future.wait(ids.skip(i).take(parallel).map((id) async {
          final host = Uri.tryParse(id)?.host ?? '';
          var image = '';
          if (host != 'news.google.com') {
            try {
              final html = await client.fetch(id);
              final found = await compute(_coverImage, (html, id));
              image = found ?? '';
            } catch (_) {
              return; // sem rede: tenta na próxima agregação
            }
          }
          await repo.setImage(id, image);
        }));
      }
    } catch (_) {
      // Capa é enfeite: nunca derruba a agregação.
    }
  }
}

String? _coverImage((String html, String url) job) =>
    extractArticleImages(job.$1, baseUrl: job.$2, max: 1).firstOrNull;

final rssAggregatorProvider = Provider<RssAggregator>(RssAggregator.new);

/// Dispara a agregação nos horários agendados enquanto o app está aberto e
/// recupera horários perdidos ao abrir/retomar ([checkNow]). Agendamento em
/// segundo plano pelo SO (app fechado) não é feito aqui.
class RssScheduler {
  RssScheduler(this._ref) {
    _ref.listen<AsyncValue<RssSchedule>>(
      rssScheduleProvider,
      (_, next) {
        if (next.hasValue) _arm(next.value!);
      },
      fireImmediately: true,
    );
    _ref.onDispose(() => _timer?.cancel());
  }

  final Ref _ref;
  Timer? _timer;

  void _arm(RssSchedule schedule) {
    _timer?.cancel();
    final now = DateTime.now();
    if (schedule.isDue(now)) {
      unawaited(_runSafely());
    }
    final wait = schedule.nextSlotAfter(now).difference(now);
    _timer = Timer(wait, _runSafely);
  }

  Future<void> _runSafely() async {
    try {
      await _ref.read(rssAggregatorProvider).run();
    } catch (_) {
      // Sem rede: tenta de novo no próximo resume/horário.
    }
  }

  /// Chamado ao retomar o app.
  void checkNow() {
    final schedule = _ref.read(rssScheduleProvider).valueOrNull;
    if (schedule != null) _arm(schedule);
  }
}

final rssSchedulerProvider = Provider<RssScheduler>(RssScheduler.new);

/// Por que o texto da matéria não pode ser exibido no app.
enum ArticleFailure { youtube, googleNews, network, http, noText }

/// Resultado da extração: [text] ou o motivo ([failure] + [detail] técnico).
class ArticleContent {
  const ArticleContent(String this.text)
      : failure = null,
        detail = null;
  const ArticleContent.failed(ArticleFailure this.failure, [this.detail])
      : text = null;

  final String? text;
  final ArticleFailure? failure;
  final String? detail;
}

/// Conteúdo da matéria para leitura no app. Usa o texto já guardado; senão
/// baixa a página, extrai em isolate e guarda (fica disponível offline).
final rssArticleContentProvider =
    FutureProvider.autoDispose.family<ArticleContent, String>((ref, id) async {
  final repo = ref.read(rssArticleRepositoryProvider);
  final item = await ref.read(rssItemProvider(id).future);
  if (item?.content != null) return ArticleContent(item!.content!);
  // Vídeo do YouTube não tem matéria para extrair (a página é um SPA).
  if (item?.isYoutube ?? false) {
    return const ArticleContent.failed(ArticleFailure.youtube);
  }
  final String html;
  try {
    html = await ref.read(rssApiClientProvider).fetch(id);
  } on RssFetchException catch (e) {
    return ArticleContent.failed(ArticleFailure.http, 'HTTP ${e.statusCode}');
  } catch (e) {
    return ArticleContent.failed(ArticleFailure.network, '$e');
  }
  final text = await compute(extractArticleText, html);
  if (text == null) {
    return Uri.tryParse(id)?.host == 'news.google.com'
        ? const ArticleContent.failed(ArticleFailure.googleNews)
        : ArticleContent.failed(
            ArticleFailure.noText, 'HTML: ${html.length} bytes');
  }
  await repo.setContent(id, text);
  if (item != null) {
    await ref.read(searchIndexerProvider).index([
      rssSearchDoc(RssItem(
        category: item.category,
        sourceName: item.sourceName,
        title: item.title,
        link: item.link,
        publishedAt: item.publishedAt,
        summary: item.summary,
        content: text,
        saved: item.saved,
      )),
    ]);
  }
  return ArticleContent(text);
});

/// Marca/desmarca "ler depois". Ao salvar, tenta já baixar o conteúdo para
/// leitura offline (falha silenciosa: o item fica salvo mesmo assim).
Future<void> toggleRssSaved(WidgetRef ref, RssItem item) async {
  final repo = ref.read(rssArticleRepositoryProvider);
  await repo.setSaved(item.id, !item.saved);
  if (!item.saved) {
    // Offline completo: texto + imagens (imagens só se a rede permitir).
    try {
      final cache = ref.read(offlineCacheProvider);
      if (cache != null) {
        await cache.cacheArticle(item);
      } else if (item.content == null) {
        await ref.read(rssArticleContentProvider(item.id).future);
      }
    } catch (_) {}
  }
}

/// Reconstrói o índice de busca a partir dos itens RSS já guardados quando o
/// índice está vazio (primeira execução com a feature, ou banco derivado
/// apagado). O índice é derivado e local — nunca sincroniza.
final searchBackfillProvider = FutureProvider<void>((ref) async {
  final index = ref.read(searchIndexRepositoryProvider);
  if (index == null || await index.count() > 0) return;
  final items = await ref
      .read(rssArticleRepositoryProvider)
      .watchItems(RssCategory.values)
      .first;
  await ref
      .read(searchIndexerProvider)
      .index([for (final i in items) rssSearchDoc(i)]);
});

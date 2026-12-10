import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/llm_notes_repository.dart';
import '../../data/local/llm_settings_local_repository.dart';
import '../../data/local/rank_repository.dart';
import '../../data/local/secure_llm_key_store.dart';
import '../../data/providers.dart';
import '../../data/remote/llm_client.dart';
import '../dedupe/dedupe.dart';
import '../dedupe/dedupe_providers.dart';
import '../rank/rank_model.dart';
import '../rss/rss_category.dart';
import '../rss/rss_providers.dart';
import '../rules/feed_rule.dart';
import '../rules/rules_providers.dart';
import '../search/search_hit.dart';
import '../search/search_providers.dart';
import 'llm_models.dart';
import 'llm_service.dart';

final llmClientProvider = Provider<LlmClient>((ref) {
  final c = LlmClient();
  ref.onDispose(c.close);
  return c;
});

final llmSettingsRepositoryProvider = Provider<LlmSettingsRepository>(
  (ref) => LlmSettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final llmSettingsProvider = StreamProvider<LlmSettings>(
  (ref) => ref.watch(llmSettingsRepositoryProvider).watchSettings(),
);

final llmKeyStoreProvider = Provider<LlmKeyStore>((ref) => SecureLlmKeyStore());

final llmNotesRepositoryProvider = Provider<LlmNotesRepository?>((ref) {
  final index = ref.watch(localIndexDatabaseProvider);
  return index == null ? null : LlmNotesRepository(index);
});

final llmServiceProvider = Provider<LlmService>((ref) => LlmService(
      client: ref.watch(llmClientProvider),
      settings: () => ref.read(llmSettingsProvider.future),
      apiKey: () => ref.read(llmKeyStoreProvider).read(),
      notes: ref.watch(llmNotesRepositoryProvider),
    ));

/// Notas de relevância da LLM por id de item RSS.
final llmRssScoresProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final repo = ref.watch(llmNotesRepositoryProvider);
  return repo == null ? const {} : repo.scores(SearchSource.rss);
});

/// Resumo da LLM de um item (gerado sob demanda).
final llmItemNoteProvider = FutureProvider.autoDispose
    .family<LlmItemNote?, ({SearchSource source, String id})>((ref, k) async {
  final repo = ref.watch(llmNotesRepositoryProvider);
  return repo?.note(k.source, k.id);
});

final latestBriefingProvider =
    FutureProvider.autoDispose<Briefing?>((ref) async {
  final repo = ref.watch(llmNotesRepositoryProvider);
  if (repo == null) return null;
  // Briefing da edição (manhã/noite) mais recente.
  final all = await repo.briefings(limit: 10);
  for (final b in all) {
    if (b.kind == 'morning' || b.kind == 'evening') return b;
  }
  return null;
});

final briefingsProvider =
    FutureProvider.autoDispose<List<Briefing>>((ref) async {
  final repo = ref.watch(llmNotesRepositoryProvider);
  return repo == null ? const [] : repo.briefings();
});

final rankRepositoryProvider = Provider<RankRepository?>((ref) {
  final index = ref.watch(localIndexDatabaseProvider);
  return index == null ? null : RankRepository(index);
});

final rankModelProvider = FutureProvider.autoDispose<RankModel?>((ref) async {
  return ref.watch(rankRepositoryProvider)?.load();
});

/// Roda a edição (manhã/noite) após cada agregação: pontua os itens novos e
/// guarda o briefing. Falha silenciosa — a aba funciona sem IA.
class LlmEditionRunner {
  LlmEditionRunner(this._ref);

  final Ref _ref;
  bool _running = false;

  Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      final service = _ref.read(llmServiceProvider);
      final notes = _ref.read(llmNotesRepositoryProvider);
      if (notes == null || !await service.isReady()) return;
      final settings = await _ref.read(llmSettingsProvider.future);
      final rules = await _ref.read(feedRulesProvider.future);
      final scored = await notes.scores(SearchSource.rss);
      final items = await _ref
          .read(rssArticleRepositoryProvider)
          .watchItems(RssCategory.values)
          .first;
      final fresh = FeedRuleEngine.apply(
        [
          for (final i in items)
            if (!scored.containsKey(i.id)) i
        ],
        rules,
        source: SearchSource.rss,
        title: (i) => i.title,
      ).take(settings.itemsPerEdition).toList();
      if (fresh.isEmpty) return;
      final now = DateTime.now();
      final kind = now.hour < 14 ? 'morning' : 'evening';
      final result = await service.scoreAndBrief(
        source: SearchSource.rss,
        items: [
          for (final i in fresh)
            LlmInputItem(
              id: i.id,
              title: i.title,
              source: i.sourceName,
              summary: i.summary,
            ),
        ],
        editionLabel: kind == 'morning' ? 'manhã' : 'noite',
      );
      final briefing = result?.briefing;
      if (briefing != null) {
        await notes.saveBriefing(Briefing(
          id: 0,
          kind: kind,
          editionAt: now,
          text: briefing,
          model: settings.model,
        ));
      }
      _ref.invalidate(llmRssScoresProvider);
      _ref.invalidate(latestBriefingProvider);
      _ref.invalidate(briefingsProvider);
    } catch (_) {
      // Sem rede/chave inválida: tenta na próxima agregação.
    } finally {
      _running = false;
    }
  }
}

final llmEditionRunnerProvider =
    Provider<LlmEditionRunner>(LlmEditionRunner.new);

/// Linha de `item_links` (itens já vistos).
typedef LinkRow = ({
  SearchSource source,
  String itemId,
  String title,
  String label,
  String? url,
  int day,
});

enum DigestPeriod { daily, weekly }

/// Digest diário/semanal (#6): reaproveita regras (#8) e dedupe (#7) como
/// pré-filtro e o ranking (#9) para escolher o que entra.
class DigestService {
  DigestService(this._ref);

  final Ref _ref;

  static int _epochDay(DateTime d) =>
      d.toUtc().millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

  /// Candidatos → regras (mute) → dedupe → ordena por nota combinada → top N.
  Future<List<LlmInputItem>> selectItems(DigestPeriod period,
      {int limit = 40}) async {
    final index = _ref.read(searchIndexRepositoryProvider);
    if (index == null) return const [];
    final days = period == DigestPeriod.daily ? 1 : 7;
    final links = await index.linksSince(_epochDay(DateTime.now()) - days + 1);
    final rules = await _ref.read(feedRulesProvider.future);
    final scores =
        await _ref.read(llmNotesRepositoryProvider)?.scores(SearchSource.rss) ??
            {};
    final model = await _ref.read(rankRepositoryProvider)?.load();
    final rss = {
      for (final i in await _ref
          .read(rssArticleRepositoryProvider)
          .watchItems(RssCategory.values)
          .first)
        i.id: i,
    };

    var rows = [
      for (final l in links)
        if (!FeedRuleEngine.evaluate(rules, source: l.source, title: l.title)
            .muted)
          l,
    ];
    rows = await collapseDuplicates(
      rows,
      (l) => DedupeItem(
          source: l.source,
          id: l.itemId,
          title: l.title,
          url: l.url,
          day: l.day),
    );
    int scoreOf(LinkRow l) {
      final local = model == null
          ? 50
          : model.score(
              rankFeatures(l.title, l.label.isEmpty ? l.source.name : l.label));
      return combineScores(
        local: local,
        llm: l.source == SearchSource.rss ? scores[l.itemId] : null,
      );
    }

    rows.sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));
    return [
      for (final l in rows.take(limit))
        LlmInputItem(
          id: l.itemId,
          title: l.title,
          source: l.label.isEmpty ? l.source.name : l.label,
          summary: l.source == SearchSource.rss ? rss[l.itemId]?.summary : null,
        ),
    ];
  }

  Future<Briefing?> generate(DigestPeriod period) async {
    final notes = _ref.read(llmNotesRepositoryProvider);
    final service = _ref.read(llmServiceProvider);
    if (notes == null || !await service.isReady()) return null;
    final items = await selectItems(period);
    final text = await service.digest(
      items: items,
      periodLabel:
          period == DigestPeriod.daily ? 'últimas 24 horas' : 'últimos 7 dias',
    );
    if (text == null) return null;
    final settings = await _ref.read(llmSettingsProvider.future);
    final b = Briefing(
      id: 0,
      kind: period.name,
      editionAt: DateTime.now(),
      text: text,
      model: settings.model,
    );
    await notes.saveBriefing(b);
    _ref.invalidate(briefingsProvider);
    return b;
  }

  /// Gera sozinho o digest do dia (e o semanal às segundas/se faltar uma
  /// semana) quando `digestAuto` está ligado. Chamado após cada agregação.
  Future<void> maybeAutoGenerate() async {
    try {
      final settings = await _ref.read(llmSettingsProvider.future);
      final notes = _ref.read(llmNotesRepositoryProvider);
      if (!settings.enabled || !settings.digestAuto || notes == null) return;
      final now = DateTime.now();
      final all = await notes.briefings(limit: 60);
      bool has(String kind, Duration within) => all
          .any((b) => b.kind == kind && now.difference(b.editionAt) < within);
      if (!has('daily', const Duration(hours: 20))) {
        await generate(DigestPeriod.daily);
      }
      if (now.weekday == DateTime.monday &&
          !has('weekly', const Duration(days: 6))) {
        await generate(DigestPeriod.weekly);
      }
    } catch (_) {}
  }
}

final digestServiceProvider = Provider<DigestService>(DigestService.new);

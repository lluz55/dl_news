import '../../data/local/llm_notes_repository.dart';
import '../../data/remote/llm_client.dart';
import '../search/search_hit.dart';
import 'llm_models.dart';
import 'llm_prompts.dart';

/// Orquestra as chamadas à LLM (opt-in). Nunca lança por "não configurado":
/// [isReady] é false e os métodos retornam null — a app funciona sem IA.
class LlmService {
  LlmService({
    required this.client,
    required this.settings,
    required this.apiKey,
    required this.notes,
  });

  final LlmClient client;
  final Future<LlmSettings> Function() settings;
  final Future<String?> Function() apiKey;
  final LlmNotesRepository? notes;

  /// Habilitado, com aviso de privacidade aceito e URL válida.
  Future<bool> isReady() async {
    final s = await settings();
    return s.enabled &&
        s.privacyAcknowledged &&
        LlmClient.isValidBaseUrl(s.baseUrl) &&
        s.model.trim().isNotEmpty;
  }

  Future<String> _chat(
    LlmSettings s,
    List<Map<String, String>> messages, {
    bool json = false,
  }) async =>
      client.chat(
        baseUrl: s.baseUrl,
        model: s.model.trim(),
        messages: messages,
        apiKey: await apiKey(),
        jsonMode: json,
      );

  /// Modelos publicados pelo provedor configurado. Lança [LlmException].
  Future<List<String>> listModels() async => client.listModels(
        baseUrl: (await settings()).baseUrl,
        apiKey: await apiKey(),
      );

  /// Testa credenciais com um pedido mínimo. Lança [LlmException].
  Future<void> testConnection() async {
    final s = await settings();
    await _chat(s, const [
      {'role': 'user', 'content': 'Responda apenas: ok'},
    ]);
  }

  /// Resumo sob demanda de uma matéria (envia o texto extraído).
  Future<String?> summarizeArticle({
    required SearchSource source,
    required String itemId,
    required String title,
    required String text,
  }) async {
    if (!await isReady()) return null;
    final s = await settings();
    final out =
        (await _chat(s, buildSummarizePrompt(title: title, text: text))).trim();
    await notes?.saveSummary(source, itemId, out, s.model);
    return out;
  }

  /// Pontua [items] em lotes (limitado a `itemsPerEdition`), grava as notas
  /// e devolve o briefing do primeiro lote que o trouxe. JSON inválido →
  /// 1 retry por lote; depois desiste do lote em silêncio.
  Future<LlmScoring?> scoreAndBrief({
    required SearchSource source,
    required List<LlmInputItem> items,
    required String editionLabel,
  }) async {
    if (items.isEmpty || !await isReady()) return null;
    final s = await settings();
    final limited = items.take(s.itemsPerEdition).toList();
    final all = <LlmItemNote>[];
    String? briefing;
    for (final batch in batches(limited, 40)) {
      final ids = {for (final i in batch) i.id};
      LlmScoring? parsed;
      for (var attempt = 0; attempt < 2 && parsed == null; attempt++) {
        try {
          final raw = await _chat(
            s,
            buildScoringPrompt(
              interests: s.interests,
              items: batch,
              editionLabel: editionLabel,
            ),
            json: true,
          );
          parsed = parseScoringResponse(raw, ids);
        } on LlmException {
          if (attempt == 1) rethrow;
        }
      }
      if (parsed == null) continue;
      all.addAll(parsed.notes);
      briefing ??= parsed.briefing;
    }
    await notes?.saveNotes(source, all, s.model);
    return LlmScoring(notes: all, briefing: briefing);
  }

  /// Digest em Markdown sobre [items] já pré-filtrados.
  Future<String?> digest({
    required List<LlmInputItem> items,
    required String periodLabel,
  }) async {
    if (items.isEmpty || !await isReady()) return null;
    final s = await settings();
    return (await _chat(
      s,
      buildDigestPrompt(
        interests: s.interests,
        items: items.take(60).toList(),
        periodLabel: periodLabel,
      ),
    ))
        .trim();
  }
}

import 'dart:convert';

import 'llm_models.dart';

const _maxSummaryChars = 280;
const _maxArticleChars = 12000;

String _clip(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max)}…';

/// Prompt de pontuação + briefing para um lote de itens.
List<Map<String, String>> buildScoringPrompt({
  required String interests,
  required List<LlmInputItem> items,
  required String editionLabel,
}) {
  final payload = [
    for (final i in items)
      {
        'id': i.id,
        'fonte': i.source,
        'titulo': i.title,
        if (i.summary != null && i.summary!.isNotEmpty)
          'resumo': _clip(i.summary!, _maxSummaryChars),
      },
  ];
  return [
    {
      'role': 'system',
      'content': 'Você é um curador de notícias. Responda SOMENTE com JSON '
          'válido no formato {"items":[{"id":"...","score":0-100,'
          '"summary":"1-2 frases em português"}],"briefing":"parágrafo curto '
          'em português com os destaques"}. Use exatamente os ids recebidos. '
          'Score alto = muito relevante para os interesses do leitor.',
    },
    {
      'role': 'user',
      'content': 'Edição: $editionLabel\n'
          'Interesses do leitor: ${interests.trim().isEmpty ? '(gerais)' : interests.trim()}\n'
          'Itens:\n${jsonEncode(payload)}',
    },
  ];
}

/// Prompt de resumo de uma matéria (sob demanda; envia o texto extraído).
List<Map<String, String>> buildSummarizePrompt({
  required String title,
  required String text,
}) =>
    [
      {
        'role': 'system',
        'content': 'Resuma a matéria em português, em até 5 tópicos curtos '
            '(use "- " no início de cada). Seja fiel ao texto; não invente.',
      },
      {
        'role': 'user',
        'content': 'Título: $title\n\n${_clip(text, _maxArticleChars)}',
      },
    ];

/// Prompt do digest diário/semanal sobre itens já pré-filtrados.
List<Map<String, String>> buildDigestPrompt({
  required String interests,
  required List<LlmInputItem> items,
  required String periodLabel,
}) =>
    [
      {
        'role': 'system',
        'content': 'Você escreve um briefing de notícias em português, em '
            'Markdown: um parágrafo de abertura e depois tópicos agrupados '
            'por assunto, citando a fonte entre parênteses. Seja conciso e '
            'fiel aos títulos/resumos; não invente fatos.',
      },
      {
        'role': 'user',
        'content': 'Período: $periodLabel\n'
            'Interesses: ${interests.trim().isEmpty ? '(gerais)' : interests.trim()}\n'
            'Itens:\n${jsonEncode([
              for (final i in items)
                {
                  'fonte': i.source,
                  'titulo': i.title,
                  if (i.summary != null && i.summary!.isNotEmpty)
                    'resumo': _clip(i.summary!, _maxSummaryChars),
                },
            ])}',
      },
    ];

/// Parse tolerante da resposta de pontuação: aceita cercas ```json, texto
/// ao redor e ids desconhecidos (ignorados); score é limitado a 0–100.
/// Retorna `null` se não houver JSON utilizável (chamador faz 1 retry).
LlmScoring? parseScoringResponse(String raw, Set<String> validIds) {
  final start = raw.indexOf('{');
  final end = raw.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(raw.substring(start, end + 1));
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final items = decoded['items'];
  final notes = <LlmItemNote>[];
  if (items is List) {
    for (final e in items) {
      if (e is! Map) continue;
      final id = e['id']?.toString();
      if (id == null || !validIds.contains(id)) continue;
      final score = e['score'];
      final n = score is num ? score.round() : int.tryParse('$score');
      if (n == null) continue;
      final summary = e['summary']?.toString().trim();
      notes.add(LlmItemNote(
        id: id,
        score: n.clamp(0, 100),
        summary:
            (summary == null || summary.isEmpty) ? null : _clip(summary, 400),
      ));
    }
  }
  final briefing = decoded['briefing']?.toString().trim();
  if (notes.isEmpty && (briefing == null || briefing.isEmpty)) return null;
  return LlmScoring(
    notes: notes,
    briefing: (briefing == null || briefing.isEmpty) ? null : briefing,
  );
}

/// Divide [items] em lotes de até [size].
List<List<T>> batches<T>(List<T> items, int size) => [
      for (var i = 0; i < items.length; i += size)
        items.sublist(i, i + size > items.length ? items.length : i + size),
    ];

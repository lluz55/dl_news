/// Item enviado à LLM: só título + resumo do feed + fonte (nunca o texto
/// completo — custo e privacidade, ver llm-summaries.md).
class LlmInputItem {
  const LlmInputItem({
    required this.id,
    required this.title,
    required this.source,
    this.summary,
  });

  final String id;
  final String title;
  final String source;
  final String? summary;
}

/// Nota de relevância (0–100) + resumo curto de um item. Derivado e local.
class LlmItemNote {
  const LlmItemNote({required this.id, required this.score, this.summary});

  final String id;
  final int score;
  final String? summary;
}

class LlmScoring {
  const LlmScoring({this.notes = const [], this.briefing});

  final List<LlmItemNote> notes;
  final String? briefing;
}

/// Configuração do resumo por IA. `apiKey` vive só no storage seguro.
class LlmSettings {
  const LlmSettings({
    this.enabled = false,
    this.privacyAcknowledged = false,
    this.baseUrl = 'https://api.openai.com/v1',
    this.model = 'gpt-4o-mini',
    this.interests = '',
    this.itemsPerEdition = 40,
    this.digestAuto = false,
  });

  static const defaults = LlmSettings();
  static const minItems = 10;
  static const maxItems = 100;

  final bool enabled;
  final bool privacyAcknowledged;
  final String baseUrl;
  final String model;
  final String interests;
  final int itemsPerEdition;

  /// Gera digest diário/semanal sozinho após as agregações.
  final bool digestAuto;

  LlmSettings copyWith({
    bool? enabled,
    bool? privacyAcknowledged,
    String? baseUrl,
    String? model,
    String? interests,
    int? itemsPerEdition,
    bool? digestAuto,
  }) =>
      LlmSettings(
        enabled: enabled ?? this.enabled,
        privacyAcknowledged: privacyAcknowledged ?? this.privacyAcknowledged,
        baseUrl: baseUrl ?? this.baseUrl,
        model: model ?? this.model,
        interests: interests ?? this.interests,
        itemsPerEdition: itemsPerEdition ?? this.itemsPerEdition,
        digestAuto: digestAuto ?? this.digestAuto,
      );
}

abstract class LlmSettingsRepository {
  Stream<LlmSettings> watchSettings();
  Future<void> save(LlmSettings settings);
}

/// Armazena a chave de API fora do SQLite (storage seguro da plataforma).
abstract class LlmKeyStore {
  Future<String?> read();
  Future<void> write(String? key);
}

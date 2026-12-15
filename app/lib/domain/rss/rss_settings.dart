import 'dart:convert';

import 'rss_category.dart';

/// Configurações da aba RSS: categorias habilitadas (filtram os feeds
/// buscados e os chips exibidos na aba) — persistidas como JSON em
/// `app_preferences.rss_categories` (mesmo padrão LWW das demais prefs).
class RssSettings {
  const RssSettings({
    required this.enabledCategories,
    this.disabledFeeds = const {},
    this.removedFeeds = const {},
    this.priorityCategories = const [],
    this.priorityKeywords = const [],
  });

  /// Default liga tudo — o usuário descobre os chips ao abrir a aba e pode
  /// reduzir na tela de configurações.
  static const defaults = RssSettings(
    enabledCategories: RssCategory.values,
  );

  final List<RssCategory> enabledCategories;

  /// URLs de fontes padrão desativadas / removidas pelo usuário.
  final Set<String> disabledFeeds;
  final Set<String> removedFeeds;

  /// Temas que aparecem primeiro, na ordem escolhida.
  final List<RssCategory> priorityCategories;

  /// Palavras-chave que aparecem antes de qualquer categoria.
  final List<String> priorityKeywords;

  /// A fonte padrão [url] deve ser buscada e exibida?
  bool isFeedActive(String url) =>
      !disabledFeeds.contains(url) && !removedFeeds.contains(url);

  bool isEnabled(RssCategory category) => enabledCategories.contains(category);

  RssSettings copyWith({
    List<RssCategory>? enabledCategories,
    Set<String>? disabledFeeds,
    Set<String>? removedFeeds,
    List<RssCategory>? priorityCategories,
    List<String>? priorityKeywords,
  }) =>
      RssSettings(
        enabledCategories: enabledCategories ?? this.enabledCategories,
        disabledFeeds: disabledFeeds ?? this.disabledFeeds,
        removedFeeds: removedFeeds ?? this.removedFeeds,
        priorityCategories: priorityCategories ?? this.priorityCategories,
        priorityKeywords: priorityKeywords ?? this.priorityKeywords,
      );

  /// Acrescenta os campos de fontes e prioridade (colunas `rss_sources` e
  /// `rss_priority`), com a mesma tolerância de [decode].
  RssSettings withExtras(String? sources, String? priority) {
    Map<String, dynamic> map(String? json) {
      if (json == null || json.isEmpty) return const {};
      try {
        final v = jsonDecode(json);
        return v is Map<String, dynamic> ? v : const {};
      } on FormatException {
        return const {};
      }
    }

    List<String> strings(Object? v) =>
        v is List ? v.whereType<String>().toList() : const [];
    final s = map(sources);
    final p = map(priority);
    final byName = RssCategory.values.asNameMap();
    return copyWith(
      disabledFeeds: strings(s['disabled']).toSet(),
      removedFeeds: strings(s['removed']).toSet(),
      priorityCategories: [
        for (final n in strings(p['categories']))
          if (byName[n] != null) byName[n]!,
      ],
      priorityKeywords: strings(p['keywords']),
    );
  }

  String encodeSources() => jsonEncode({
        'disabled': disabledFeeds.toList(),
        'removed': removedFeeds.toList(),
      });

  String encodePriority() => jsonEncode({
        'categories': [for (final c in priorityCategories) c.dbValue],
        'keywords': priorityKeywords,
      });

  /// Validação tolerante: entradas desconhecidas (ex.: categoria removida em
  /// update do app) são descartadas, não quebram o parse. Lista vazia é um
  /// estado válido ("usuário desligou tudo"), diferente de coluna ausente
  /// (nunca salvo), que cai no default.
  static RssSettings decode(String? json) {
    if (json == null || json.isEmpty) return defaults;
    try {
      final list = jsonDecode(json) as List<dynamic>;
      final cats = list
          .whereType<String>()
          .map((v) => RssCategory.values.where((c) => c.name == v).firstOrNull)
          .whereType<RssCategory>()
          .toSet()
          .toList(growable: false);
      return RssSettings(enabledCategories: cats);
    } on FormatException {
      return defaults;
    }
  }

  static String encode(RssSettings settings) => jsonEncode(
        settings.enabledCategories.map((c) => c.dbValue).toList(),
      );
}

abstract class RssSettingsRepository {
  Stream<RssSettings> watchSettings();
  Future<void> setEnabledCategories(List<RssCategory> categories);

  /// Grava fontes desativadas/removidas e a prioridade de temas.
  Future<void> saveExtras(RssSettings settings);
}

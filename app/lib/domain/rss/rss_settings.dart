import 'dart:convert';

import 'rss_category.dart';

/// Configurações da aba RSS: categorias habilitadas (filtram os feeds
/// buscados e os chips exibidos na aba) — persistidas como JSON em
/// `app_preferences.rss_categories` (mesmo padrão LWW das demais prefs).
class RssSettings {
  const RssSettings({required this.enabledCategories});

  /// Default liga tudo — o usuário descobre os chips ao abrir a aba e pode
  /// reduzir na tela de configurações.
  static const defaults = RssSettings(
    enabledCategories: RssCategory.values,
  );

  final List<RssCategory> enabledCategories;

  bool isEnabled(RssCategory category) => enabledCategories.contains(category);

  RssSettings copyWith({List<RssCategory>? enabledCategories}) => RssSettings(
        enabledCategories: enabledCategories ?? this.enabledCategories,
      );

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
}

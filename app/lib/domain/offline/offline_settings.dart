/// Preferências do cache offline (roadmap #2). Sincronizam como o resto das
/// preferências (colunas de `app_preferences`).
class OfflineSettings {
  const OfflineSettings({this.budgetMb = 200, this.unmeteredOnly = true});

  static const defaults = OfflineSettings();
  static const minBudgetMb = 50;
  static const maxBudgetMb = 2000;

  /// Orçamento de disco para as imagens em cache (MB).
  final int budgetMb;

  /// Só pré-baixa em rede não medida (Wi-Fi/ethernet).
  final bool unmeteredOnly;

  int get budgetBytes => budgetMb * 1024 * 1024;

  OfflineSettings copyWith({int? budgetMb, bool? unmeteredOnly}) =>
      OfflineSettings(
        budgetMb: budgetMb ?? this.budgetMb,
        unmeteredOnly: unmeteredOnly ?? this.unmeteredOnly,
      );
}

abstract class OfflineSettingsRepository {
  Stream<OfflineSettings> watchSettings();
  Future<void> setBudgetMb(int mb);
  Future<void> setUnmeteredOnly(bool value);
}

/// Preferências de leitura do usuário: tamanho da fonte e se o conteúdo
/// deve usar fonte monoespaçada. Persiste entre sessões via
/// [ReaderSettingsRepository] e sincroniza entre dispositivos pelo mesmo
/// store CRDT local.
class ReaderSettings {
  const ReaderSettings({
    required this.fontSize,
    required this.useMonoFont,
  });

  static const defaults = ReaderSettings(
    fontSize: 16.0,
    useMonoFont: false,
  );

  /// Tamanho mínimo/máximo e passo para os botões +/–.
  static const minFontSize = 12.0;
  static const maxFontSize = 24.0;
  static const fontSizeStep = 2.0;

  final double fontSize;
  final bool useMonoFont;

  ReaderSettings copyWith({
    double? fontSize,
    bool? useMonoFont,
  }) =>
      ReaderSettings(
        fontSize: fontSize ?? this.fontSize,
        useMonoFont: useMonoFont ?? this.useMonoFont,
      );
}

abstract class ReaderSettingsRepository {
  Stream<ReaderSettings> watchReaderSettings();

  Future<void> setFontSize(double size);

  Future<void> setUseMonoFont(bool value);
}

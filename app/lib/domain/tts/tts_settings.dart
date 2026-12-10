/// Motor escolhido: voz do sistema (padrão) ou Kokoro (neural, offline).
enum TtsEngineKind { system, kokoro }

class TtsSettings {
  const TtsSettings({
    this.engine = TtsEngineKind.system,
    this.voiceSid = 42,
    this.speed = 1.0,
    this.kokoroAck = false,
  });

  static const defaults = TtsSettings();
  static const minSpeed = 0.7;
  static const maxSpeed = 1.6;

  final TtsEngineKind engine;

  /// Id do falante no Kokoro (`pf_dora` = 42).
  final int voiceSid;
  final double speed;

  /// Aviso de download (tamanho/rede) aceito.
  final bool kokoroAck;

  TtsSettings copyWith({
    TtsEngineKind? engine,
    int? voiceSid,
    double? speed,
    bool? kokoroAck,
  }) =>
      TtsSettings(
        engine: engine ?? this.engine,
        voiceSid: voiceSid ?? this.voiceSid,
        speed: speed ?? this.speed,
        kokoroAck: kokoroAck ?? this.kokoroAck,
      );
}

abstract class TtsSettingsRepository {
  Stream<TtsSettings> watchSettings();
  Future<void> save(TtsSettings s);
}

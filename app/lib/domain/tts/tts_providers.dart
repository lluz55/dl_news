import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/tts_settings_local_repository.dart';
import '../../data/providers.dart';
import '../../data/tts/kokoro_model_manager.dart';
import '../../data/tts/kokoro_tts_engine.dart';
import '../../data/tts/system_tts_engine.dart';
import 'tts_controller.dart';
import 'tts_settings.dart';

final ttsSettingsRepositoryProvider = Provider<TtsSettingsRepository>(
  (ref) => TtsSettingsLocalRepository(ref.watch(appDatabaseProvider)),
);

final ttsSettingsProvider = StreamProvider<TtsSettings>(
  (ref) => ref.watch(ttsSettingsRepositoryProvider).watchSettings(),
);

final kokoroManagerProvider = Provider<KokoroModelManager>((ref) {
  final m = KokoroModelManager();
  ref.onDispose(m.close);
  return m;
});

final kokoroInstalledProvider = FutureProvider.autoDispose<bool>(
  (ref) async =>
      !kIsWeb && await ref.watch(kokoroManagerProvider).isInstalled(),
);

/// Progresso do download do Kokoro (0..1) ou `null` quando não está baixando.
class KokoroDownload extends StateNotifier<double?> {
  KokoroDownload(this._ref) : super(null);

  final Ref _ref;
  Object? lastError;

  Future<void> start() async {
    if (state != null) return;
    lastError = null;
    state = 0;
    try {
      await _ref
          .read(kokoroManagerProvider)
          .download(onProgress: (p) => state = p);
    } catch (e) {
      lastError = e;
    } finally {
      state = null;
      _ref.invalidate(kokoroInstalledProvider);
    }
  }
}

final kokoroDownloadProvider =
    StateNotifierProvider<KokoroDownload, double?>(KokoroDownload.new);

/// Kokoro se escolhido **e** instalado; senão voz do sistema (também o
/// fallback enquanto o modelo não baixou e na Web).
Future<TtsEngine> _buildEngine(Ref ref) async {
  final s = await ref.read(ttsSettingsProvider.future);
  if (!kIsWeb && s.engine == TtsEngineKind.kokoro) {
    final m = ref.read(kokoroManagerProvider);
    if (await m.isInstalled()) {
      return KokoroTtsEngine(manager: m, sid: s.voiceSid);
    }
  }
  return SystemTtsEngine();
}

final ttsControllerProvider =
    StateNotifierProvider<TtsController, TtsState>((ref) {
  final c = TtsController(
    engine: () => _buildEngine(ref),
    speed: () =>
        ref.read(ttsSettingsProvider).valueOrNull?.speed ??
        TtsSettings.defaults.speed,
  );
  // Trocar motor/voz descarta o motor atual (recriado no próximo play).
  ref.listen<AsyncValue<TtsSettings>>(ttsSettingsProvider, (prev, next) {
    final a = prev?.valueOrNull, b = next.valueOrNull;
    if (a != null &&
        b != null &&
        (a.engine != b.engine || a.voiceSid != b.voiceSid)) {
      c.resetEngine();
    }
  });
  return c;
});

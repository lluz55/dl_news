import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

/// `true` se o backend `just_audio_media_kit` (libmpv) foi registrado.
bool linuxAudioBackendReady = false;

/// Registra o backend do `just_audio` no Linux (sem backend nativo lá).
/// No-op fora do Linux. Nunca lança: se a lib nativa (libmpv) não carregar,
/// quem usa o áudio cai no fallback (player do sistema / `pw-play`...).
void initLinuxAudioBackend() {
  if (kIsWeb || !Platform.isLinux) return;
  try {
    JustAudioMediaKit.ensureInitialized(
      linux: true,
      windows: false,
      android: false,
      iOS: false,
      macOS: false,
    );
    linuxAudioBackendReady = true;
  } catch (e) {
    debugPrint('just_audio_media_kit indisponível: $e');
  }
}

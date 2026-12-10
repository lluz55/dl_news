import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';

import '../../domain/tts/tts_controller.dart';

/// Voz do sistema: Android (Google TTS), Web (Web Speech API) via
/// `flutter_tts`; Linux via `spd-say`/`espeak-ng` (flutter_tts não suporta
/// Linux). Qualidade varia com o aparelho — é o padrão e o fallback do
/// Kokoro.
class SystemTtsEngine implements TtsEngine {
  FlutterTts? _tts;
  Process? _proc;

  static bool get _isLinux => !kIsWeb && Platform.isLinux;

  @override
  String get id => 'system';

  @override
  Future<bool> isAvailable() async => true;

  Future<FlutterTts> _ensure() async {
    final t = _tts;
    if (t != null) return t;
    final n = FlutterTts();
    await n.setLanguage('pt-BR');
    await n.awaitSpeakCompletion(true);
    return _tts = n;
  }

  @override
  Future<void> speak(String text, {required double speed}) async {
    if (_isLinux) {
      // spd-say -w espera terminar; -r vai de -100 a 100 (0 = normal).
      final rate = ((speed - 1.0) * 100).round().clamp(-100, 100);
      for (final cmd in [
        ['spd-say', '-w', '-l', 'pt-BR', '-r', '$rate', text],
        ['espeak-ng', '-v', 'pt-br', '-s', '${(175 * speed).round()}', text],
      ]) {
        try {
          _proc = await Process.start(cmd.first, cmd.skip(1).toList());
        } on ProcessException {
          continue;
        }
        await _proc!.exitCode;
        _proc = null;
        return;
      }
      throw UnsupportedError('instale speech-dispatcher ou espeak-ng');
    }
    final t = await _ensure();
    // flutter_tts: 0.5 = velocidade normal no Android.
    await t.setSpeechRate((0.5 * speed).clamp(0.1, 1.0));
    await t.speak(text);
  }

  @override
  Future<void> stop() async {
    _proc?.kill();
    await _tts?.stop();
  }

  @override
  Future<void> dispose() => stop();
}

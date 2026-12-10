import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'linux_audio_backend.dart';

/// Reproduz um WAV e completa quando termina (ou [stop]).
abstract class AudioOut {
  Future<void> playWav(Uint8List wav);
  Future<void> stop();
  Future<void> dispose();
}

/// Android/outros: `just_audio` sobre um arquivo temporário.
class JustAudioOut implements AudioOut {
  final AudioPlayer _player = AudioPlayer();
  File? _tmp;

  @override
  Future<void> playWav(Uint8List wav) async {
    final dir = await getTemporaryDirectory();
    final f =
        File('${dir.path}/tts_${DateTime.now().microsecondsSinceEpoch}.wav');
    await f.writeAsBytes(wav, flush: true);
    _tmp = f;
    try {
      await _player.setFilePath(f.path);
      await _player.play(); // completa ao fim da faixa
    } finally {
      unawaited(_cleanup());
    }
  }

  Future<void> _cleanup() async {
    try {
      await _tmp?.delete();
    } catch (_) {}
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

/// Linux: tenta `just_audio` (backend `just_audio_media_kit`/libmpv); se o
/// backend não está disponível ou a libmpv não carrega, cai no utilitário do
/// sistema ([ProcessAudioOut]).
class LinuxAudioOut implements AudioOut {
  JustAudioOut? _just;
  final ProcessAudioOut _proc = ProcessAudioOut();
  bool _useProcess = !linuxAudioBackendReady;

  @override
  Future<void> playWav(Uint8List wav) async {
    if (!_useProcess) {
      try {
        await (_just ??= JustAudioOut()).playWav(wav);
        return;
      } catch (_) {
        _useProcess = true; // libmpv não carregou: fallback permanente
      }
    }
    await _proc.playWav(wav);
  }

  @override
  Future<void> stop() async {
    await _just?.stop();
    await _proc.stop();
  }

  @override
  Future<void> dispose() async {
    await _just?.dispose();
    await _proc.dispose();
  }
}

/// Fallback no Linux: toca o WAV com o utilitário do sistema
/// (PipeWire/Pulse/ALSA).
class ProcessAudioOut implements AudioOut {
  Process? _proc;

  static const _players = [
    ['pw-play'],
    ['paplay'],
    ['aplay', '-q'],
  ];

  @override
  Future<void> playWav(Uint8List wav) async {
    final dir = await getTemporaryDirectory();
    final f =
        File('${dir.path}/tts_${DateTime.now().microsecondsSinceEpoch}.wav');
    await f.writeAsBytes(wav, flush: true);
    try {
      for (final cmd in _players) {
        try {
          _proc = await Process.start(cmd.first, [...cmd.skip(1), f.path]);
        } on ProcessException {
          continue;
        }
        await _proc!.exitCode;
        return;
      }
      throw UnsupportedError('nenhum player de áudio (pw-play/paplay/aplay)');
    } finally {
      _proc = null;
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  @override
  Future<void> stop() async => _proc?.kill();

  @override
  Future<void> dispose() => stop();
}

AudioOut createAudioOut() =>
    (!kIsWeb && Platform.isLinux) ? LinuxAudioOut() : JustAudioOut();

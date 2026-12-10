import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../../domain/tts/tts_controller.dart';
import 'audio_out.dart';
import 'kokoro_model_manager.dart';
import 'wav.dart';

/// Síntese neural offline (Kokoro int8 via sherpa-onnx), **em isolate de
/// longa duração** (SPEC §11: nada de cripto/DSP pesado na thread de UI).
/// O modelo é carregado uma vez no worker; cada trecho vira WAV e é tocado
/// por [AudioOut].
class KokoroTtsEngine implements TtsEngine {
  KokoroTtsEngine({
    required this.manager,
    required this.sid,
    AudioOut? audio,
  }) : _audio = audio ?? createAudioOut();

  final KokoroModelManager manager;
  final int sid;
  final AudioOut _audio;
  _Worker? _worker;
  bool _stopped = false;

  @override
  String get id => 'kokoro';

  @override
  Future<bool> isAvailable() => manager.isInstalled();

  @override
  Future<void> speak(String text, {required double speed}) async {
    _stopped = false;
    _worker ??= await _Worker.start(await manager.paths());
    final audio = await _worker!.synth(text, sid, speed);
    if (_stopped) return;
    await _audio.playWav(encodeWav(audio.samples, audio.sampleRate));
  }

  @override
  Future<void> stop() async {
    _stopped = true;
    await _audio.stop();
  }

  @override
  Future<void> dispose() async {
    _stopped = true;
    _worker?.dispose();
    _worker = null;
    await _audio.dispose();
  }
}

class _Synth {
  const _Synth(this.samples, this.sampleRate);

  final Float32List samples;
  final int sampleRate;
}

class _Worker {
  _Worker._(this._isolate, this._send, this._events);

  final Isolate _isolate;
  final SendPort _send;
  final Stream<dynamic> _events;
  int _next = 0;

  static Future<_Worker> start(KokoroPaths paths) async {
    final rx = ReceivePort();
    final isolate = await Isolate.spawn(_entry, (
      rx.sendPort,
      paths.model,
      paths.voices,
      paths.tokens,
      paths.espeakData
    ));
    final events = rx.asBroadcastStream();
    final first = await events.first;
    if (first is String) {
      isolate.kill(priority: Isolate.immediate);
      throw StateError('falha ao carregar o modelo de voz');
    }
    return _Worker._(isolate, first as SendPort, events);
  }

  Future<_Synth> synth(String text, int sid, double speed) async {
    final id = _next++;
    final reply = _events.firstWhere((m) => m is List && m[0] == id);
    _send.send([id, text, sid, speed]);
    final m = await reply as List;
    if (m[1] == null) throw StateError('síntese falhou');
    return _Synth(m[1] as Float32List, m[2] as int);
  }

  void dispose() => _isolate.kill(priority: Isolate.immediate);

  static void _entry((SendPort, String, String, String, String) args) {
    final (out, model, voices, tokens, espeak) = args;
    sherpa.OfflineTts tts;
    try {
      sherpa.initBindings();
      tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          kokoro: sherpa.OfflineTtsKokoroModelConfig(
            model: model,
            voices: voices,
            tokens: tokens,
            dataDir: espeak,
          ),
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
      ));
    } catch (_) {
      out.send('error');
      return;
    }
    final rx = ReceivePort();
    out.send(rx.sendPort);
    rx.listen((dynamic msg) {
      final m = msg as List;
      try {
        final a = tts.generate(
            text: m[1] as String, sid: m[2] as int, speed: m[3] as double);
        out.send([m[0], a.samples, a.sampleRate]);
      } catch (_) {
        out.send([m[0], null, 0]);
      }
    });
  }
}

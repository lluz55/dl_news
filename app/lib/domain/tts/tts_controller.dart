import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sentences.dart';

/// Motor de voz. Cada implementação fala **um trecho** por chamada e
/// completa quando o trecho termina (ou [stop] é chamado).
abstract class TtsEngine {
  /// `system` ou `kokoro`.
  String get id;

  /// `false` se indisponível nesta plataforma/estado (modelo não baixado…).
  Future<bool> isAvailable();

  Future<void> speak(String text, {required double speed});

  Future<void> stop();

  Future<void> dispose();
}

enum TtsStatus { idle, loading, playing, paused }

class TtsState {
  const TtsState({
    this.status = TtsStatus.idle,
    this.title,
    this.index = 0,
    this.total = 0,
    this.error,
  });

  final TtsStatus status;
  final String? title;
  final int index;
  final int total;
  final Object? error;

  bool get isActive => status != TtsStatus.idle;

  TtsState copyWith({TtsStatus? status, int? index, Object? error}) => TtsState(
        status: status ?? this.status,
        title: title,
        index: index ?? this.index,
        total: total,
        error: error,
      );
}

/// Fila de leitura: lê o texto trecho a trecho, com pausar/continuar/pular.
/// Pausar para o trecho atual e retoma **dele** (motores neurais não
/// suportam pausa no meio da síntese).
class TtsController extends StateNotifier<TtsState> {
  TtsController({
    required Future<TtsEngine> Function() engine,
    required double Function() speed,
  })  : _engineFactory = engine,
        _speed = speed,
        super(const TtsState());

  final Future<TtsEngine> Function() _engineFactory;
  final double Function() _speed;

  List<String> _sentences = const [];
  int _generation = 0;
  TtsEngine? _engine;

  Future<void> play({required String title, required String text}) async {
    await stop();
    _sentences = splitSentences(text);
    if (_sentences.isEmpty) return;
    state = TtsState(
      status: TtsStatus.loading,
      title: title,
      total: _sentences.length,
    );
    await _runFrom(0);
  }

  Future<void> _runFrom(int start) async {
    final gen = ++_generation;
    try {
      _engine ??= await _engineFactory();
      if (gen != _generation) return;
      for (var i = start; i < _sentences.length; i++) {
        if (gen != _generation) return;
        state = state.copyWith(status: TtsStatus.playing, index: i);
        await _engine!.speak(_sentences[i], speed: _speed());
      }
      if (gen == _generation) state = const TtsState();
    } catch (e) {
      if (gen == _generation) {
        state = TtsState(title: state.title, total: state.total, error: e);
      }
    }
  }

  Future<void> pause() async {
    if (state.status != TtsStatus.playing) return;
    _generation++;
    state = state.copyWith(status: TtsStatus.paused);
    await _engine?.stop();
  }

  Future<void> resume() async {
    if (state.status != TtsStatus.paused) return;
    state = state.copyWith(status: TtsStatus.loading);
    await _runFrom(state.index);
  }

  Future<void> skip(int delta) async {
    if (!state.isActive) return;
    final next = (state.index + delta).clamp(0, _sentences.length - 1);
    final wasPaused = state.status == TtsStatus.paused;
    _generation++;
    await _engine?.stop();
    state = state.copyWith(status: TtsStatus.loading, index: next);
    if (wasPaused) {
      state = state.copyWith(status: TtsStatus.paused);
    } else {
      await _runFrom(next);
    }
  }

  Future<void> stop() async {
    _generation++;
    await _engine?.stop();
    state = const TtsState();
  }

  /// Troca de motor (config alterada): descarta o atual.
  Future<void> resetEngine() async {
    await stop();
    await _engine?.dispose();
    _engine = null;
  }

  @override
  void dispose() {
    _generation++;
    _engine?.dispose();
    super.dispose();
  }
}

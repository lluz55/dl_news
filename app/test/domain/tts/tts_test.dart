import 'dart:async';

import 'package:dl_news/domain/tts/sentences.dart';
import 'package:dl_news/domain/tts/tts_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeEngine implements TtsEngine {
  final spoken = <String>[];
  Completer<void>? _current;
  bool autoComplete = true;

  @override
  String get id => 'fake';
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<void> speak(String text, {required double speed}) async {
    spoken.add(text);
    if (autoComplete) return;
    _current = Completer<void>();
    await _current!.future;
  }

  void finishCurrent() => _current?.complete();

  @override
  Future<void> stop() async {
    if (_current?.isCompleted == false) _current!.complete();
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('splitSentences', () {
    test('divide por frase e parágrafo, juntando as muito curtas', () {
      final r = splitSentences(
        'Primeira frase bem longa o bastante para ficar sozinha aqui. Segunda frase também longa o suficiente.\n\nOk. Sim.',
      );
      expect(r.length, greaterThanOrEqualTo(2));
      expect(r.last, 'Ok. Sim.');
    });

    test('respeita o teto de tamanho', () {
      final long = List.filled(80, 'palavra').join(' ');
      final r = splitSentences(long, maxLen: 100);
      expect(r.every((s) => s.length <= 100), isTrue);
      expect(r.join(' '), long);
    });

    test('texto vazio', () => expect(splitSentences('  \n '), isEmpty));
  });

  test('stripMarkdown remove marcadores, links e código', () {
    expect(
      stripMarkdown('# Título\n- item **forte** com [link](http://x)\n`code`'),
      'Título\nitem forte com link\ncode',
    );
  });

  group('TtsController', () {
    test('lê todos os trechos em ordem e volta a idle', () async {
      final e = FakeEngine();
      final c = TtsController(engine: () async => e, speed: () => 1);
      await c.play(
        title: 't',
        text: 'Primeira frase bem longa o bastante para ficar sozinha aqui.\n\n'
            'Segunda frase bem longa o bastante para ficar sozinha aqui também.',
      );
      expect(e.spoken.length, 2);
      expect(c.state.status, TtsStatus.idle);
    });

    test('pausar e retomar continua do mesmo trecho', () async {
      final e = FakeEngine()..autoComplete = false;
      final c = TtsController(engine: () async => e, speed: () => 1);
      final done = c.play(
        title: 't',
        text: 'Trecho um bem longo o bastante para ficar sozinho aqui.\n\n'
            'Trecho dois bem longo o bastante para ficar sozinho aqui.',
      );
      await Future<void>.delayed(Duration.zero);
      expect(c.state.status, TtsStatus.playing);
      expect(c.state.index, 0);
      await c.pause();
      expect(c.state.status, TtsStatus.paused);
      await done;
      final resumed = c.resume();
      await Future<void>.delayed(Duration.zero);
      expect(e.spoken.last, startsWith('Trecho um'));
      e.finishCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(c.state.index, 1);
      await c.stop();
      await resumed;
      expect(c.state.status, TtsStatus.idle);
    });

    test('erro do motor vai para o estado e para a leitura', () async {
      final c = TtsController(
        engine: () async => throw StateError('sem modelo'),
        speed: () => 1,
      );
      await c.play(
          title: 't',
          text: 'Uma frase razoavelmente longa para o teste de erro.');
      expect(c.state.error, isA<StateError>());
      expect(c.state.status, TtsStatus.idle);
    });
  });
}

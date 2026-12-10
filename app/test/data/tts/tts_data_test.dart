import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dl_news/data/remote/connectivity_network_policy.dart';
import 'package:dl_news/data/tts/kokoro_model_manager.dart';
import 'package:dl_news/data/tts/wav.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encodeWav: cabeçalho RIFF/PCM16 e amostras clampadas', () {
    final wav = encodeWav(Float32List.fromList([0, 1, -1, 2]), 24000);
    final b = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(b.getUint32(24, Endian.little), 24000);
    expect(b.getUint32(40, Endian.little), 8);
    expect(wav.length, 44 + 8);
    expect(b.getInt16(44, Endian.little), 0);
    expect(b.getInt16(46, Endian.little), 32767);
    expect(b.getInt16(48, Endian.little), -32767);
    expect(b.getInt16(50, Endian.little), 32767);
  });

  test('KokoroModelManager.selectFiles só pega o necessário para pt', () {
    final files = KokoroModelManager.selectFiles([
      {'type': 'directory', 'path': 'espeak-ng-data'},
      {'type': 'file', 'path': 'model.int8.onnx', 'size': 100},
      {'type': 'file', 'path': 'voices.bin', 'size': 10},
      {'type': 'file', 'path': 'tokens.txt', 'size': 1},
      {'type': 'file', 'path': 'espeak-ng-data/pt_dict', 'size': 5},
      {'type': 'file', 'path': 'dict/jieba.dict.utf8', 'size': 99},
      {'type': 'file', 'path': 'lexicon-zh.txt', 'size': 99},
    ]);
    expect(files.map((f) => f.path), [
      'model.int8.onnx',
      'voices.bin',
      'tokens.txt',
      'espeak-ng-data/pt_dict'
    ]);
  });

  test('voz padrão pt-BR é pf_dora (sid 42)', () {
    expect(KokoroModelManager.voices.first, (name: 'pf_dora', sid: 42));
  });

  group('ConnectivityNetworkPolicy.allowsPrefetch', () {
    bool ok(List<ConnectivityResult> r, {required bool unmetered}) =>
        ConnectivityNetworkPolicy.allowsPrefetch(r, unmeteredOnly: unmetered);

    test('sem rede nunca', () {
      expect(ok([ConnectivityResult.none], unmetered: false), isFalse);
      expect(ok([], unmetered: false), isFalse);
    });
    test('celular só se não exigir rede não medida', () {
      expect(ok([ConnectivityResult.mobile], unmetered: true), isFalse);
      expect(ok([ConnectivityResult.mobile], unmetered: false), isTrue);
    });
    test('wifi/ethernet liberam', () {
      expect(ok([ConnectivityResult.wifi], unmetered: true), isTrue);
      expect(
          ok([ConnectivityResult.ethernet, ConnectivityResult.vpn],
              unmetered: true),
          isTrue);
    });
  });
}

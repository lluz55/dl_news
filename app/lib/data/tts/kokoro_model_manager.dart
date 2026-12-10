import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Caminhos do modelo Kokoro instalado.
class KokoroPaths {
  const KokoroPaths(this.dir);

  final String dir;
  String get model => p.join(dir, 'model.int8.onnx');
  String get voices => p.join(dir, 'voices.bin');
  String get tokens => p.join(dir, 'tokens.txt');
  String get espeakData => p.join(dir, 'espeak-ng-data');
}

/// Baixa o Kokoro (int8, multilíngue — pt-BR via espeak-ng) **sob demanda**
/// do Hugging Face (nunca vai no APK). Só os arquivos necessários para pt:
/// `model.int8.onnx`, `voices.bin`, `tokens.txt` e `espeak-ng-data/`. Sem
/// dependência de descompactação (arquivos individuais). Licença Apache-2.0.
class KokoroModelManager {
  KokoroModelManager(
      {http.Client? client, Future<Directory> Function()? baseDir})
      : _client = client ?? http.Client(),
        _baseDir = baseDir ?? getApplicationSupportDirectory;

  final http.Client _client;
  final Future<Directory> Function() _baseDir;

  static const repo = 'csukuangfj/kokoro-int8-multi-lang-v1_0';
  static const approxMb = 130;
  static const _doneMarker = '.complete';

  /// Voz padrão pt-BR (`pf_dora`) e demais pt: ids da `voices.bin` v1_0.
  static const voices = <({String name, int sid})>[
    (name: 'pf_dora', sid: 42),
    (name: 'pm_alex', sid: 43),
    (name: 'pm_santa', sid: 44),
  ];

  Future<KokoroPaths> paths() async =>
      KokoroPaths(p.join((await _baseDir()).path, 'tts', 'kokoro'));

  Future<bool> isInstalled() async =>
      File(p.join((await paths()).dir, _doneMarker)).exists();

  /// Arquivos do repositório que o app precisa (lista via API do HF).
  static List<({String path, int size})> selectFiles(List<dynamic> tree) => [
        for (final e in tree)
          if (e is Map && e['type'] == 'file')
            if (_wanted(e['path'] as String))
              (
                path: e['path'] as String,
                size: (e['size'] as num?)?.toInt() ?? 0
              ),
      ];

  static bool _wanted(String path) =>
      path == 'model.int8.onnx' ||
      path == 'voices.bin' ||
      path == 'tokens.txt' ||
      path.startsWith('espeak-ng-data/');

  /// Baixa tudo. [onProgress] recebe 0..1. Idempotente: pula arquivos já
  /// baixados com o tamanho certo. Lança em erro de rede (retomável).
  Future<void> download({void Function(double)? onProgress}) async {
    final base = (await paths()).dir;
    final res = await _client
        .get(Uri.parse(
            'https://huggingface.co/api/models/$repo/tree/main?recursive=true'))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw HttpException('HF tree ${res.statusCode}');
    final files = selectFiles(jsonDecode(res.body) as List<dynamic>);
    final total = files.fold<int>(0, (s, f) => s + f.size).clamp(1, 1 << 40);
    var done = 0;
    for (final f in files) {
      final target = File(p.join(base, f.path));
      if (await target.exists() && await target.length() == f.size) {
        done += f.size;
        onProgress?.call(done / total);
        continue;
      }
      await target.parent.create(recursive: true);
      final tmp = File('${target.path}.part');
      final req = http.Request('GET',
          Uri.parse('https://huggingface.co/$repo/resolve/main/${f.path}'));
      final resp = await _client.send(req).timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) {
        throw HttpException('HF ${resp.statusCode} ${f.path}');
      }
      final sink = tmp.openWrite();
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        done += chunk.length;
        onProgress?.call(done / total);
      }
      await sink.close();
      await tmp.rename(target.path);
    }
    await File(p.join(base, _doneMarker)).writeAsString('ok');
    onProgress?.call(1);
  }

  Future<void> remove() async {
    final d = Directory((await paths()).dir);
    if (await d.exists()) await d.delete(recursive: true);
  }

  Future<int> sizeOnDisk() async {
    final d = Directory((await paths()).dir);
    if (!await d.exists()) return 0;
    var total = 0;
    await for (final e in d.list(recursive: true)) {
      if (e is File) total += await e.length();
    }
    return total;
  }

  void close() => _client.close();
}

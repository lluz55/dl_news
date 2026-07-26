import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Nomes de arquivo deliberadamente neutros — nunca "chat"/"vault"/"hidden"
/// em lugar nenhum do disco (SPEC do disfarce): quem olhar a pasta de dados
/// do app só vê nomes plausíveis de cache de um leitor de notícias.
const _hiddenDatabaseFileName = 'stories_cache_v2.db';
const _panicCanaryFileName = '.stories_cache_lock';

Future<String> hiddenDatabasePath() async {
  final dir = await getApplicationSupportDirectory();
  return p.join(dir.path, _hiddenDatabaseFileName);
}

Future<String> panicCanaryPath() async {
  final dir = await getApplicationSupportDirectory();
  return p.join(dir.path, _panicCanaryFileName);
}

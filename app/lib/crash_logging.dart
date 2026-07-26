import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Registro persistente de erros não tratados.
///
/// Existe porque um crash/erro esporádico "sem log" é indiagnosticável: sem
/// isto, uma exceção assíncrona (stream de background, future não aguardado,
/// isolate) some sem deixar rastro. Aqui todo erro Dart não tratado vai para
/// o console (`flutter run`) E, fora da Web, para um arquivo em disco que
/// sobrevive ao fechamento do app.
///
/// Não captura crash NATIVO (SIGSEGV/SIGABRT) — isso o SO registra em
/// `coredumpctl`/`dmesg`, não o runtime Dart. Cobre só a camada Dart.
class CrashLogger {
  CrashLogger._();

  static final CrashLogger instance = CrashLogger._();

  File? _file;
  Future<void>? _init;

  /// Caminho do log resolvido de forma preguiçosa e uma única vez. Nunca
  /// lança: se o storage não estiver disponível, cai para só-console.
  Future<void> _ensureFile() {
    return _init ??= () async {
      if (kIsWeb) return;
      try {
        final dir = await getApplicationSupportDirectory();
        _file = File(p.join(dir.path, 'crash.log'));
      } on Object {
        _file = null;
      }
    }();
  }

  void log(Object error, StackTrace? stack, {String context = ''}) {
    final entry = '[${DateTime.now().toIso8601String()}] ($context) $error';
    debugPrint(entry);
    if (stack != null) debugPrint(stack.toString());
    unawaited(_appendToFile('$entry\n${stack ?? ''}\n\n'));
  }

  Future<void> _appendToFile(String entry) async {
    try {
      await _ensureFile();
      await _file?.writeAsString(entry, mode: FileMode.append, flush: true);
    } on Object {
      // Best-effort: o logger nunca pode ser a causa de um crash.
    }
  }
}

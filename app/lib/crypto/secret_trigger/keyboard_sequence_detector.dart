import 'package:flutter/services.dart';

import 'sequence_buffer.dart';

/// Alimenta um [SequenceBuffer] com teclas pressionadas — mecanismo de
/// gatilho secreto para Linux/Web (SPEC do disfarce), onde há teclado
/// físico.
///
/// Registrado uma única vez, alto na árvore (`main.dart`/`App`), via
/// `HardwareKeyboard.instance` — que recebe TODOS os eventos de tecla do
/// processo, não só os de um widget com foco. Nunca consome o evento
/// (retorna `false`): o app continua respondendo a teclado normalmente,
/// nada muda visualmente quando a sequência certa é digitada.
class KeyboardSequenceDetector {
  KeyboardSequenceDetector(this._buffer);

  final SequenceBuffer<LogicalKeyboardKey> _buffer;

  bool handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      _buffer.add(event.logicalKey);
    }
    return false;
  }

  void attach() => HardwareKeyboard.instance.addHandler(handleKeyEvent);

  void detach() => HardwareKeyboard.instance.removeHandler(handleKeyEvent);
}

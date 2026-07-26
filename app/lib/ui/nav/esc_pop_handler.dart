import 'package:flutter/services.dart';

import '../router.dart';

/// Escuta ESC no teclado físico e dispara [appRouter.pop] quando há rota
/// para voltar — equivalente ao botão de voltar do Android.
///
/// Segue o mesmo padrão de [KeyboardSequenceDetector]: registrado alto na
/// árvore via [HardwareKeyboard.instance], nunca consome o evento (retorna
/// `false`), só reage a KeyDown.
class EscPopHandler {
  bool handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        appRouter.canPop()) {
      appRouter.pop();
    }
    return false;
  }

  void attach() => HardwareKeyboard.instance.addHandler(handleKeyEvent);

  void detach() => HardwareKeyboard.instance.removeHandler(handleKeyEvent);
}

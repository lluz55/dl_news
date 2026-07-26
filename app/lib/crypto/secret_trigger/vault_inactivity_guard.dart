import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../domain/chat/vault_lock_settings.dart';

/// Tempo parado (sem toque/scroll/tecla) até o baú trancar sozinho — só se
/// aplica no modo [VaultLockMode.inactivity] (padrão). Complementa o
/// fechamento agressivo por perda de foco do app
/// (`main.dart:didChangeAppLifecycleState`) — aquele cobre "o app foi para
/// segundo plano"; este cobre "o app ficou em primeiro plano, esquecido,
/// sem ninguém mexendo". Configurável pelo usuário (ver
/// `VaultSecuritySettingsScreen`) — este valor é só o padrão de fábrica.
const vaultInactivityTimeout = Duration(minutes: 2);

/// Chama [onTimeout] quando [timeout] se esgota. Dois modos mutuamente
/// exclusivos (nunca os dois ao mesmo tempo, `VaultLockSettings`):
///
/// - [VaultLockMode.inactivity] (produção padrão): reseta o cronômetro a
///   cada evento de ponteiro/tecla, sem julgar se o evento "faz sentido"
///   (mesmo espírito do `SwipeSequenceDetector`: nunca rouba o gesto/tecla
///   de quem está por baixo — `Listener` translúcido + handler de teclado
///   que nunca consome o evento).
/// - [VaultLockMode.continuous]: dispara uma única vez, [timeout] depois de
///   montado — não reseta com uso, é uma duração de sessão fixa.
///
/// Limite conhecido (modo inatividade): teclado virtual do Android entrega
/// texto direto pro campo via IME, sem `KeyEvent` físico nem `Listener` do
/// Flutter — digitar uma mensagem longa só com o teclado na tela, sem tocar
/// em mais nada, pode disparar o timeout no meio. Sem solução simples sem
/// builds específicas de plataforma; documentado aqui de propósito.
class VaultInactivityGuard extends StatefulWidget {
  const VaultInactivityGuard({
    super.key,
    required this.onTimeout,
    required this.child,
    this.timeout = vaultInactivityTimeout,
    this.mode = VaultLockMode.inactivity,
  });

  final Duration timeout;
  final VaultLockMode mode;
  final VoidCallback onTimeout;
  final Widget child;

  @override
  State<VaultInactivityGuard> createState() => _VaultInactivityGuardState();
}

class _VaultInactivityGuardState extends State<VaultInactivityGuard> {
  Timer? _timer;

  bool get _resettable => widget.mode == VaultLockMode.inactivity;

  @override
  void initState() {
    super.initState();
    _startTimer();
    if (_resettable) HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void didUpdateWidget(covariant VaultInactivityGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // `initState`/`_resetTimer` só leem `widget.timeout` na criação do
    // widget ou num evento de toque/tecla — sem isto, mudar o dropdown de
    // timeout na tela de configurações (que reconstrói este widget com um
    // `timeout` novo, mas não recria o `State`) fica sem efeito até a
    // próxima interação (modo inatividade) ou até o baú trancar e
    // reabrir de novo (modo contínuo, onde `_resetTimer` nunca reinicia o
    // timer).
    if (oldWidget.mode != widget.mode) {
      if (_resettable) {
        HardwareKeyboard.instance.addHandler(_handleKeyEvent);
      } else {
        HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
      }
    }
    if (oldWidget.timeout != widget.timeout || oldWidget.mode != widget.mode) {
      _timer?.cancel();
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_resettable) HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    _resetTimer();
    return false;
  }

  void _startTimer() {
    _timer = Timer(widget.timeout, widget.onTimeout);
  }

  void _resetTimer() {
    if (!_resettable) return;
    _timer?.cancel();
    _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetTimer(),
      onPointerMove: (_) => _resetTimer(),
      onPointerHover: (_) => _resetTimer(),
      onPointerSignal: (_) => _resetTimer(),
      child: widget.child,
    );
  }
}

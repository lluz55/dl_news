import 'dart:async';

/// Buffer circular genérico para a sequência de eventos que compõe o
/// gatilho secreto do baú oculto (SPEC do disfarce). Agnóstico à fonte: só
/// sabe que recebe eventos "canônicos" de algum tipo [T] — quem alimenta o
/// buffer decide se vieram de tecla ([LogicalKeyboardKey], desktop/web).
///
/// Reseta silenciosamente se ficar [inactivityTimeout] sem receber um novo
/// evento — evita que uma sequência abandonada no meio "contamine" a
/// próxima tentativa.
class SequenceBuffer<T> {
  SequenceBuffer({
    required this.length,
    this.inactivityTimeout = const Duration(seconds: 3),
  }) : assert(length > 0);

  final int length;
  final Duration inactivityTimeout;

  final _events = <T>[];
  Timer? _resetTimer;
  final _completeController = StreamController<List<T>>.broadcast();

  /// Emite a sequência completa (tamanho [length]) toda vez que o buffer
  /// enche. O buffer já reinicia vazio antes de emitir, então duas
  /// sequências completas nunca se sobrepõem.
  Stream<List<T>> get onComplete => _completeController.stream;

  void add(T event) {
    _resetTimer?.cancel();
    _events.add(event);

    if (_events.length >= length) {
      final completed = List<T>.unmodifiable(_events);
      _events.clear();
      _completeController.add(completed);
      return;
    }

    _resetTimer = Timer(inactivityTimeout, _events.clear);
  }

  void dispose() {
    _resetTimer?.cancel();
    _completeController.close();
  }
}

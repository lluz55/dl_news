import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/keyboard_sequence_detector.dart';
import 'package:dl_news/crypto/secret_trigger/sequence_buffer.dart';

KeyDownEvent _downEvent(LogicalKeyboardKey key) => KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyA,
      logicalKey: key,
      timeStamp: Duration.zero,
    );

KeyUpEvent _upEvent(LogicalKeyboardKey key) => KeyUpEvent(
      physicalKey: PhysicalKeyboardKey.keyA,
      logicalKey: key,
      timeStamp: Duration.zero,
    );

void main() {
  test('KeyDownEvent alimenta o buffer; KeyUpEvent é ignorado', () async {
    final buffer = SequenceBuffer<LogicalKeyboardKey>(length: 2);
    final detector = KeyboardSequenceDetector(buffer);
    final completed = <List<LogicalKeyboardKey>>[];
    buffer.onComplete.listen(completed.add);

    detector.handleKeyEvent(_downEvent(LogicalKeyboardKey.keyA));
    detector.handleKeyEvent(_upEvent(LogicalKeyboardKey.keyA));
    detector.handleKeyEvent(_downEvent(LogicalKeyboardKey.keyB));
    await Future<void>.delayed(Duration.zero);

    expect(completed, [
      [LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyB],
    ]);
    buffer.dispose();
  });

  test('handleKeyEvent nunca consome o evento', () {
    final buffer = SequenceBuffer<LogicalKeyboardKey>(length: 5);
    final detector = KeyboardSequenceDetector(buffer);

    expect(
      detector.handleKeyEvent(_downEvent(LogicalKeyboardKey.keyA)),
      isFalse,
    );
    buffer.dispose();
  });
}

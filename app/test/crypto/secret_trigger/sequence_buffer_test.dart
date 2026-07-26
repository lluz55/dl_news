import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/crypto/secret_trigger/sequence_buffer.dart';

void main() {
  test('emite a sequência quando atinge o tamanho configurado', () async {
    final buffer = SequenceBuffer<int>(length: 3);
    final completed = <List<int>>[];
    buffer.onComplete.listen(completed.add);

    buffer.add(1);
    buffer.add(2);
    await Future<void>.delayed(Duration.zero);
    expect(completed, isEmpty);

    buffer.add(3);
    await Future<void>.delayed(Duration.zero);

    expect(completed, [
      [1, 2, 3],
    ]);
    buffer.dispose();
  });

  test(
    'reinicia vazio depois de emitir — sequências não se sobrepõem',
    () async {
      final buffer = SequenceBuffer<int>(length: 2);
      final completed = <List<int>>[];
      buffer.onComplete.listen(completed.add);

      buffer.add(1);
      buffer.add(2); // completa [1, 2]
      buffer.add(2);
      buffer.add(1); // completa [2, 1], não [2, 2, 1]
      await Future<void>.delayed(Duration.zero);

      expect(completed, [
        [1, 2],
        [2, 1],
      ]);
      buffer.dispose();
    },
  );

  test('reseta silenciosamente depois do timeout de inatividade', () async {
    final buffer = SequenceBuffer<int>(
      length: 3,
      inactivityTimeout: const Duration(milliseconds: 20),
    );
    final completed = <List<int>>[];
    buffer.onComplete.listen(completed.add);

    buffer.add(1);
    buffer.add(2);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    buffer.add(3); // sequência abandonada foi resetada — isto não completa
    await Future<void>.delayed(Duration.zero);

    expect(completed, isEmpty);
    buffer.dispose();
  });
}

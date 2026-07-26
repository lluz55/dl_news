import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/hidden/panic_canary.dart';

void main() {
  late Directory tempDir;
  late String path;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('panic_canary_test');
    path = '${tempDir.path}/canary.sqlite';
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  const panicKey = [1, 2, 3, 4, 5, 6, 7, 8];
  const wrongKey = [9, 9, 9, 9, 9, 9, 9, 9];

  test('tryOpen retorna false quando o canário ainda não existe', () async {
    expect(await PanicCanary.tryOpen(cipherKey: panicKey, path: path), isFalse);
  });

  test(
    'setup cria o canário; tryOpen com a mesma chave retorna true',
    () async {
      await PanicCanary.setup(cipherKey: panicKey, path: path);

      expect(
        await PanicCanary.tryOpen(cipherKey: panicKey, path: path),
        isTrue,
      );
    },
  );

  test('tryOpen com a chave errada retorna false (não lança)', () async {
    await PanicCanary.setup(cipherKey: panicKey, path: path);

    expect(await PanicCanary.tryOpen(cipherKey: wrongKey, path: path), isFalse);
  });
}

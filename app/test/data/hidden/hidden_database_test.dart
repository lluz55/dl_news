import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/hidden/hidden_database.dart';

void main() {
  late Directory tempDir;
  late String path;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('hidden_database_test');
    path = '${tempDir.path}/db.sqlite';
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  const revealKey = [1, 2, 3, 4, 5, 6, 7, 8];
  const wrongKey = [9, 9, 9, 9, 9, 9, 9, 9];

  test('tryOpen retorna null quando o arquivo ainda não existe', () async {
    final result = await HiddenDatabase.tryOpen(
      cipherKey: revealKey,
      path: path,
    );
    expect(result, isNull);
  });

  test(
    'setup cria o baú; tryOpen com a mesma chave abre e persiste dados',
    () async {
      final created = await HiddenDatabase.setup(
        cipherKey: revealKey,
        path: path,
      );
      await created.crdt.execute(
        "INSERT INTO chat_contacts (pubkey, alias) VALUES ('abc', 'fulano')",
      );
      await created.close();

      final reopened = await HiddenDatabase.tryOpen(
        cipherKey: revealKey,
        path: path,
      );
      expect(reopened, isNotNull);
      final rows = await reopened!.crdt.query(
        'SELECT alias FROM chat_contacts',
      );
      expect(rows.single['alias'], 'fulano');
      await reopened.close();
    },
  );

  test('tryOpen com a chave errada retorna null (não lança)', () async {
    final created = await HiddenDatabase.setup(
      cipherKey: revealKey,
      path: path,
    );
    await created.close();

    final result = await HiddenDatabase.tryOpen(
      cipherKey: wrongKey,
      path: path,
    );
    expect(result, isNull);
  });
}

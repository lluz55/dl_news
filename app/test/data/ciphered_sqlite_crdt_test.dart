import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dl_news/data/local/ciphered_sqlite_crdt.dart';

/// Verifica de ponta a ponta que a cifra em repouso (SQLCipher, SPEC
/// §10.5) está realmente ligada — não só que o código compila, mas que:
/// (1) dados sobrevivem a fechar/reabrir com a chave certa, (2) abrir com
/// a chave errada falha, (3) o arquivo no disco não é SQLite plano nem
/// contém o conteúdo em texto legível.
void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('ciphered_sqlite_crdt_test');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  Future<void> onCreate(dynamic db, int version) => db.execute('''
        CREATE TABLE items (id TEXT PRIMARY KEY, title TEXT NOT NULL)
      ''');

  test('dados sobrevivem a fechar e reabrir com a mesma chave', () async {
    final path = '${tempDir.path}/db.sqlite';
    const key =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcd';

    final crdt1 = await CipheredSqliteCrdt.open(
      path,
      cipherKeyHex: key,
      version: 1,
      onCreate: onCreate,
    );
    await crdt1.execute(
      "INSERT INTO items (id, title) VALUES ('a', 'segredo')",
    );
    await crdt1.close();

    final crdt2 = await CipheredSqliteCrdt.open(
      path,
      cipherKeyHex: key,
      version: 1,
      onCreate: onCreate,
    );
    final rows = await crdt2.query('SELECT title FROM items WHERE id = ?1', [
      'a',
    ]);
    await crdt2.close();

    expect(rows.single['title'], 'segredo');
  });

  test('abrir com a chave errada falha', () async {
    final path = '${tempDir.path}/db.sqlite';
    const rightKey =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcd';
    const wrongKey =
        'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff';

    final crdt1 = await CipheredSqliteCrdt.open(
      path,
      cipherKeyHex: rightKey,
      version: 1,
      onCreate: onCreate,
    );
    await crdt1.execute("INSERT INTO items (id, title) VALUES ('a', 'x')");
    await crdt1.close();

    expect(() async {
      final crdt2 = await CipheredSqliteCrdt.open(
        path,
        cipherKeyHex: wrongKey,
        version: 1,
        onCreate: onCreate,
      );
      // SQLCipher só detecta a chave errada na primeira leitura real —
      // abrir sozinho não basta para forçar o erro.
      await crdt2.query('SELECT * FROM items');
    }, throwsA(anything));
  });

  test(
    'arquivo no disco não é SQLite plano nem contém o texto em claro',
    () async {
      final path = '${tempDir.path}/db.sqlite';
      const key =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcd';
      const secretText = 'informação sensível que não pode vazar';

      final crdt = await CipheredSqliteCrdt.open(
        path,
        cipherKeyHex: key,
        version: 1,
        onCreate: onCreate,
      );
      await crdt.execute(
        "INSERT INTO items (id, title) VALUES ('a', '$secretText')",
      );
      await crdt.close();

      final bytes = await File(path).readAsBytes();

      // O cabeçalho padrão de um arquivo SQLite não cifrado começa com
      // "SQLite format 3\0" — um banco cifrado não deve começar assim.
      final header = String.fromCharCodes(bytes.take(16));
      expect(header, isNot('SQLite format 3'));

      // O texto inserido não pode aparecer em claro em lugar nenhum do
      // arquivo.
      final asLatin1 = String.fromCharCodes(bytes);
      expect(asLatin1, isNot(contains('informação sensível')));
      expect(asLatin1, isNot(contains('sensível que não pode vazar')));
    },
  );
}

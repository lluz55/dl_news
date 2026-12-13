import 'dart:async';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqlite_crdt/sqlite_crdt.dart';

/// Adaptador mínimo de `Database`/`DatabaseExecutor` do sqflite para a
/// interface `DatabaseApi` que `SqlCrdt` espera. Equivalente ao `ExecutorApi`
/// interno de `package:sqlite_crdt` (`lib/src/sqlite_api.dart`) — não
/// exportado publicamente pelo pacote, por isso reimplementado aqui: é a
/// única forma de estender `SqlCrdt` com um `onConfigure` (necessário para
/// `PRAGMA key`) sem depender de um caminho `src/` instável do pacote.
class _ExecutorApi extends DatabaseApi {
  _ExecutorApi(this._db);
  final DatabaseExecutor _db;

  @override
  Future<void> execute(String sql, [List<Object?>? args]) =>
      _db.execute(sql, args);

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? args]) =>
      _db.rawQuery(sql, args);

  @override
  Future<void> transaction(Future<void> Function(ReadWriteApi api) actions) {
    assert(_db is Database, 'Cannot start a transaction within a transaction');
    return (_db as Database).transaction((t) => actions(_ExecutorApi(t)));
  }
}

/// Como `SqliteCrdt` (`package:sqlite_crdt`), mas com o banco cifrado em
/// repouso via SQLCipher (SPEC §10.5). A chave é aplicada em `onConfigure`
/// — a única instrução que roda antes de `onCreate`/qualquer outra consulta
/// tocar a conexão; é o único ponto em que isto é possível, já que
/// `SqliteCrdt.open()` (a API pública do pacote) não expõe esse hook.
///
/// A biblioteca nativa SQLCipher em si (ABI-compatível com sqlite3) não é
/// escolhida aqui em código Dart: `package:sqlite3` >=3.0 resolve isso via
/// build hooks, configurado em `app/pubspec.yaml`
/// (`hooks.user_defines.sqlite3.source: sqlcipher`) — sem isso, `PRAGMA
/// key` falha silenciosamente e o banco continua em texto plano (ver
/// `doc/hook.md` do pacote `sqlite3`).
class CipheredSqliteCrdt extends SqlCrdt {
  CipheredSqliteCrdt._(this._db) : super(_ExecutorApi(_db));

  final Database _db;

  /// [cipherKeyHex]: 64 caracteres hex (32 bytes) — ver
  /// `DatabaseCipherKeyManager` (`app/lib/crypto/`). Nunca é logado nem
  /// aparece em nenhuma mensagem de erro deste método.
  static Future<CipheredSqliteCrdt> open(
    String path, {
    required String cipherKeyHex,
    int? version,
    FutureOr<void> Function(CrdtTableExecutor db, int version)? onCreate,
    FutureOr<void> Function(CrdtTableExecutor db, int from, int to)? onUpgrade,
  }) =>
      _open(
        databaseFactoryFfi,
        path,
        onConfigure: (db) => db.execute("PRAGMA key = \"x'$cipherKeyHex'\";"),
        version: version,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
      );

  /// Web: IndexedDB via `sqflite_common_ffi_web` (worker `web/sqflite_sw.js` +
  /// `web/sqlite3.wasm`). Sem cifra — SQLCipher não roda no navegador e a
  /// chave Nostr nunca fica na Web (SPEC §10.1). A fábrica é passada aqui
  /// explicitamente porque `SqliteCrdt.open` detecta Web por
  /// `dart.library.html`, que não existe em builds `--wasm` — lá ele
  /// tentaria a fábrica FFI e falharia.
  static Future<CipheredSqliteCrdt> openWeb(
    String name, {
    int? version,
    FutureOr<void> Function(CrdtTableExecutor db, int version)? onCreate,
    FutureOr<void> Function(CrdtTableExecutor db, int from, int to)? onUpgrade,
  }) =>
      _open(
        databaseFactoryFfiWeb,
        name,
        version: version,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
      );

  static Future<CipheredSqliteCrdt> _open(
    DatabaseFactory factory,
    String path, {
    OnDatabaseConfigureFn? onConfigure,
    int? version,
    FutureOr<void> Function(CrdtTableExecutor db, int version)? onCreate,
    FutureOr<void> Function(CrdtTableExecutor db, int from, int to)? onUpgrade,
  }) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: onConfigure,
        onCreate: onCreate == null
            ? null
            : (db, version) =>
                onCreate(CrdtTableExecutor(_ExecutorApi(db)), version),
        onUpgrade: onUpgrade == null
            ? null
            : (db, from, to) =>
                onUpgrade(CrdtTableExecutor(_ExecutorApi(db)), from, to),
      ),
    );

    final crdt = CipheredSqliteCrdt._(db);
    await crdt.init();
    return crdt;
  }

  @override
  Future<Iterable<String>> getTables() async => (await _db.rawQuery('''
        SELECT name FROM sqlite_schema
        WHERE type = 'table' AND name NOT LIKE 'sqlite_%'
      ''')).map((e) => e['name'] as String);

  @override
  Future<Iterable<String>> getTableKeys(String table) async =>
      (await _db.rawQuery(
        '''
         SELECT name FROM pragma_table_info(?1)
         WHERE pk > 0
       ''',
        [table],
      ))
          .map((e) => e['name'] as String);

  Future<void> close() => _db.close();
}

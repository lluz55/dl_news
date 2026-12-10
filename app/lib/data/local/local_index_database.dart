import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../crypto/database_cipher_key_manager.dart';

/// Banco **local-only** (nunca sincroniza) para dados derivados: índice de
/// busca (FTS5), links para deduplicação, cache offline, eventos de leitura,
/// pesos de ranking, etc.
///
/// Fica separado do store CRDT ([AppDatabase]) porque `sqlite_crdt` assume
/// que *toda* tabela tem colunas HLC e as inclui nos changesets — índices
/// derivados e estatísticas pessoais não podem sair do dispositivo. Mesma
/// cifra em repouso (SQLCipher, SPEC §10.5), mesma chave. Ver
/// knowledge/concepts/local-index.md.
///
/// Versionamento próprio ([schemaVersion]); cada feature que mexe aqui sobe a
/// versão e acrescenta um passo em [_onUpgrade] + a criação em [_createAll].
class LocalIndexDatabase {
  LocalIndexDatabase._(this.db, {required this.hasFts});

  final Database db;

  /// `true` se o SQLite/SQLCipher em uso tem FTS5. Senão `search_docs` é uma
  /// tabela comum e a busca usa `LIKE` (ver `SearchIndexRepository`).
  final bool hasFts;

  static const schemaVersion = 7;

  static Future<void> _onCreate(Database db, int version) async {
    await _createSearchDocs(db);
    await _createRest(db);
  }

  static Future<void> _createRest(Database db) async {
    await _createItemLinks(db);
    await _createOfflineAssets(db);
    await _createReadEvents(db);
    await _createLlmTables(db);
    await _createRankWeights(db);
    await _createItemTags(db);
  }

  static Future<void> _onUpgrade(Database db, int from, int to) async {
    if (from < 1) await _createSearchDocs(db);
    if (from < 2) await _createItemLinks(db);
    if (from < 3) await _createOfflineAssets(db);
    if (from < 4) await _createReadEvents(db);
    if (from < 5) await _createLlmTables(db);
    if (from < 6) await _createRankWeights(db);
    if (from < 7) await _createItemTags(db);
  }

  /// v1: índice de busca. FTS5 com `unicode61 remove_diacritics 2` (busca
  /// "acao" acha "ação"); colunas `source`/`item_id` não indexadas.
  static Future<void> _createSearchDocs(Database db) async {
    try {
      await db.execute(
        'CREATE VIRTUAL TABLE IF NOT EXISTS search_docs USING fts5('
        'title, body, source UNINDEXED, item_id UNINDEXED, '
        "tokenize = 'unicode61 remove_diacritics 2')",
      );
    } catch (_) {
      await db.execute(
        'CREATE TABLE IF NOT EXISTS search_docs ('
        'title TEXT, body TEXT, source TEXT, item_id TEXT)',
      );
    }
  }

  /// v2: URL canônica/dia de cada item visto, para deduplicação entre fontes.
  static Future<void> _createItemLinks(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS item_links (
        source TEXT NOT NULL,
        item_id TEXT NOT NULL,
        title TEXT NOT NULL,
        label TEXT NOT NULL DEFAULT '',
        url TEXT,
        canonical TEXT,
        day INTEGER NOT NULL,
        PRIMARY KEY (source, item_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS item_links_canonical '
      'ON item_links (canonical)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS item_links_day ON item_links (day)',
    );
  }

  /// v3: imagens em cache para leitura offline (arquivos deste aparelho).
  static Future<void> _createOfflineAssets(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_assets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        article_id TEXT NOT NULL,
        url TEXT NOT NULL,
        path TEXT NOT NULL,
        bytes INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS offline_assets_article '
      'ON offline_assets (article_id)',
    );
  }

  /// v4: eventos de leitura (estatísticas pessoais; nunca saem do aparelho).
  static Future<void> _createReadEvents(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS read_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source TEXT NOT NULL,
        item_id TEXT NOT NULL,
        label TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS read_events_started '
      'ON read_events (started_at)',
    );
  }

  /// v5: notas da LLM (score/resumo por item) e briefings/digests gerados.
  /// Derivados e locais: recalculados por aparelho, não sincronizam.
  static Future<void> _createLlmTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS llm_notes (
        source TEXT NOT NULL,
        item_id TEXT NOT NULL,
        score INTEGER,
        summary TEXT,
        model TEXT,
        created_at INTEGER NOT NULL,
        PRIMARY KEY (source, item_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS briefings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        edition_at INTEGER NOT NULL,
        text TEXT NOT NULL,
        model TEXT
      )
    ''');
  }

  /// v6: pesos do ranking pessoal (tokens do título + fonte). Só locais.
  static Future<void> _createRankWeights(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rank_weights (
        token TEXT NOT NULL PRIMARY KEY,
        pos REAL NOT NULL DEFAULT 0,
        neg REAL NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rank_trained (
        source TEXT NOT NULL,
        item_id TEXT NOT NULL,
        label INTEGER NOT NULL,
        PRIMARY KEY (source, item_id)
      )
    ''');
  }

  /// v7: tags automáticas (TF-IDF/LLM) dos itens vistos. Derivadas e locais;
  /// as coleções manuais (que sincronizam) ficam no store CRDT.
  static Future<void> _createItemTags(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS item_tags (
        source TEXT NOT NULL,
        item_id TEXT NOT NULL,
        tag TEXT NOT NULL,
        PRIMARY KEY (source, item_id, tag)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS item_tags_tag ON item_tags (tag)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS term_df (
        term TEXT NOT NULL PRIMARY KEY,
        df INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<bool> _detectFts(Database db) async {
    final rows = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE name = 'search_docs'",
    );
    final sql = rows.isEmpty ? '' : (rows.first['sql'] as String? ?? '');
    return sql.toUpperCase().contains('VIRTUAL TABLE');
  }

  /// Abre o banco persistente. Retorna `null` na Web (sem backend FFI): as
  /// features derivadas degradam (busca cai para `LIKE` no store principal).
  static Future<LocalIndexDatabase?> open({
    String fileName = 'dl_news_index.db',
  }) async {
    if (kIsWeb) return null;
    if (Platform.isLinux || Platform.isWindows) sqfliteFfiInit();
    final dir = await getApplicationSupportDirectory();
    final keyHex = await DatabaseCipherKeyManager().loadOrCreate();
    final db = await databaseFactoryFfi.openDatabase(
      p.join(dir.path, fileName),
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) => db.execute("PRAGMA key = \"x'$keyHex'\";"),
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return LocalIndexDatabase._(db, hasFts: await _detectFts(db));
  }

  /// Em memória, para testes. [forceNoFts] simula SQLite sem FTS5.
  static Future<LocalIndexDatabase> openInMemory({
    bool forceNoFts = false,
  }) async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (db, v) async {
          if (forceNoFts) {
            await db.execute(
              'CREATE TABLE search_docs ('
              'title TEXT, body TEXT, source TEXT, item_id TEXT)',
            );
            await _createRest(db);
          } else {
            await _onCreate(db, v);
          }
        },
        onUpgrade: _onUpgrade,
      ),
    );
    return LocalIndexDatabase._(db, hasFts: await _detectFts(db));
  }

  Future<void> close() => db.close();
}

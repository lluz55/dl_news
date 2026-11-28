import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite_crdt/sqlite_crdt.dart';

import '../../crypto/database_cipher_key_manager.dart';
import 'ciphered_sqlite_crdt.dart';

/// Store local do app (SPEC §6): SQLite via `sqlite_crdt` — HLC + LWW por
/// campo, tombstones para soft delete. Cifra em repouso (SQLCipher, SPEC
/// §10.5) via [CipheredSqliteCrdt] em Linux/Android.
///
/// Web ainda abre sem cifra: `sqlite_crdt` não tem um backend de
/// persistência local dedicado para Web (TODO de Fase 3, ver
/// knowledge/concepts/data-model.md) e SQLCipher não se aplica a esse
/// backend de qualquer forma — não é uma regressão introduzida aqui, é uma
/// limitação já existente que continua sem solução até esse TODO fechar.
class AppDatabase {
  AppDatabase._(this.crdt, this._close);

  final SqlCrdt crdt;
  final Future<void> Function() _close;

  static const _schemaVersion = 6;

  // `db` é `dynamic` de propósito: o tipo exato do executor passado por
  // `SqliteCrdt.open`/`openInMemory` (`onCreate`) depende da versão
  // instalada do pacote — confira contra `sqlite_crdt` após `flutter pub get`
  // e troque por um import/tipo concreto se preferir tipagem estrita.
  static Future<void> _onCreate(dynamic db, int version) async {
    // Estado do usuário sobre stories do Hacker News (lido/favorito) — o
    // conteúdo em si (título, score, comentários…) nunca é guardado aqui,
    // é sempre buscado de novo da API pública (ver domain/hn/story.dart);
    // só esta preferência precisa sincronizar entre dispositivos.
    await db.execute('''
      CREATE TABLE story_user_state (
        id TEXT NOT NULL PRIMARY KEY,
        read INTEGER NOT NULL DEFAULT 0,
        favorite INTEGER NOT NULL DEFAULT 0
      )
    ''');
    // Linha única (settings.id = 'app'): configurações do usuário que não
    // são uma lista de entidades próprias — hoje só a lista de relays
    // (SPEC §7.3), guardada como JSON. Sincroniza como o resto do domínio
    // (mesmo store CRDT) para acompanhar o usuário entre dispositivos.
    await db.execute('''
      CREATE TABLE settings (
        id TEXT NOT NULL PRIMARY KEY,
        relay_urls TEXT NOT NULL
      )
    ''');
    await _createAppPreferencesTable(db);
  }

  /// v1→v2: preferências de aparência (SPEC §9.1, tema configurável) —
  /// tabela própria, não colunas extras em `settings`: cada repositório só
  /// sabe fazer `UPSERT` das próprias colunas, e as duas linhas únicas
  /// (`settings`/`app_preferences`) evoluem de forma independente.
  ///
  /// v2→v3: feed_source (hn/tabnews) + onboarding_completed.
  /// v3→v4: use_true_dark (pure black dark mode).
  /// v4→v5: use_high_contrast (WCAG AAA theme variant).
  /// v5→v6: reader_font_size + reader_mono_font (preferências de leitura).
  static Future<void> _onUpgrade(dynamic db, int from, int to) async {
    if (from < 2) await _createAppPreferencesTable(db);
    if (from < 3) await _addFeedSourceColumns(db);
    if (from < 4) await _addTrueDarkColumn(db);
    if (from < 5) await _addHighContrastColumn(db);
    if (from < 6) await _addReaderColumns(db);
  }

  static Future<void> _addTrueDarkColumn(dynamic db) async {
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN use_true_dark '
      'INTEGER NOT NULL DEFAULT 0',
    );
  }

  static Future<void> _addHighContrastColumn(dynamic db) async {
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN use_high_contrast '
      'INTEGER NOT NULL DEFAULT 0',
    );
  }

  static Future<void> _addReaderColumns(dynamic db) async {
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN reader_font_size '
      'REAL NOT NULL DEFAULT 16.0',
    );
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN reader_mono_font '
      'INTEGER NOT NULL DEFAULT 0',
    );
  }

  static Future<void> _addFeedSourceColumns(dynamic db) async {
    await db.execute(
      "ALTER TABLE app_preferences ADD COLUMN feed_source TEXT NOT NULL DEFAULT 'hn'",
    );
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN onboarding_completed '
      'INTEGER NOT NULL DEFAULT 0',
    );
  }

  static Future<void> _createAppPreferencesTable(dynamic db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_preferences (
        id TEXT NOT NULL PRIMARY KEY,
        theme_mode TEXT NOT NULL DEFAULT 'system',
        seed_color INTEGER,
        use_dynamic_color INTEGER NOT NULL DEFAULT 1,
        use_true_dark INTEGER NOT NULL DEFAULT 0,
        use_high_contrast INTEGER NOT NULL DEFAULT 0,
        feed_source TEXT NOT NULL DEFAULT 'hn',
        onboarding_completed INTEGER NOT NULL DEFAULT 0,
        reader_font_size REAL NOT NULL DEFAULT 16.0,
        reader_mono_font INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  /// Abre o banco persistente, cifrado em repouso fora da Web (SQLCipher,
  /// SPEC §10.5) — a chave vem do storage seguro da plataforma via
  /// [DatabaseCipherKeyManager], nunca de texto plano no disco.
  static Future<AppDatabase> open({String fileName = 'dl_news.db'}) async {
    if (kIsWeb) {
      final crdt = await SqliteCrdt.open(
        fileName,
        version: _schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
      return AppDatabase._(crdt, crdt.close);
    }

    if (Platform.isLinux || Platform.isWindows) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dir = await getApplicationSupportDirectory();
    final path = p.join(dir.path, fileName);
    final cipherKeyHex = await DatabaseCipherKeyManager().loadOrCreate();

    final crdt = await CipheredSqliteCrdt.open(
      path,
      cipherKeyHex: cipherKeyHex,
      version: _schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return AppDatabase._(crdt, crdt.close);
  }

  /// Banco em memória — usado em testes de widget/unidade. Nunca toca
  /// disco, então cifra em repouso não se aplica (não é chamado por código
  /// de produção).
  static Future<AppDatabase> openInMemory() async {
    final crdt = await SqliteCrdt.openInMemory(
      version: _schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return AppDatabase._(crdt, crdt.close);
  }

  /// Deltas desde o último watermark — consumido pelo sync engine para
  /// publicar um changeset (SPEC §7.2). Ver knowledge/concepts/sync.md.
  Future<CrdtChangeset> changeset({Hlc? modifiedAfter}) =>
      crdt.getChangeset(modifiedAfter: modifiedAfter);

  /// Aplica um changeset remoto — merge CRDT idempotente (SPEC §7.2).
  Future<void> merge(CrdtChangeset changeset) => crdt.merge(changeset);

  /// Reseta todas as configurações do app para o estado padrão: limpa
  /// preferências, relays e estado de leitura/favoritos. Útil para o usuário
  /// "começar de novo" — o onboarding será reapresentado na próxima inicialização.
  Future<void> resetApp() async {
    await crdt.execute('DELETE FROM app_preferences WHERE id = ?1', ['app']);
    await crdt.execute('DELETE FROM settings WHERE id = ?1', ['app']);
    await crdt.execute('DELETE FROM story_user_state', []);
  }

  Future<void> close() => _close();
}

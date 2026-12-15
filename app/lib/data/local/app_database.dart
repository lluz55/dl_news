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
/// Web persiste em IndexedDB (`sqflite_common_ffi_web`, ver
/// [CipheredSqliteCrdt.openWeb]) sem cifra: SQLCipher não roda no navegador
/// e a chave Nostr nunca fica na Web (SPEC §10.1).
class AppDatabase {
  AppDatabase._(this.crdt, this._close);

  final SqlCrdt crdt;
  final Future<void> Function() _close;

  static const _schemaVersion = 18;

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
    await _createRssArticlesTable(db);
    await _createFeedRulesTable(db);
    await _createUserFeedsTable(db);
    await _createCollectionsTables(db);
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
  /// v6→v7: rss_categories (JSON com categorias RSS habilitadas na aba RSS).
  /// v15→v16: preferências de leitura em voz alta (motor, voz, velocidade,
  /// aviso do download do Kokoro aceito).
  /// v14→v15: `rss_articles.shared` — links recebidos pelo "Compartilhar" (share
  /// target); aparecem só nos salvos, nunca nas listas dos feeds.
  /// v13→v14: coleções (tags manuais do usuário) e seus itens — sincronizam;
  /// o item guarda título/URL porque HN/TabNews não são persistidos.
  /// v12→v13: configuração do resumo por IA em `app_preferences` (sem a
  /// chave de API, que fica no storage seguro — nunca no SQLite).
  /// v11→v12: mídia dos itens RSS (`media_url`, `media_type`,
  /// `duration_seconds`) para podcasts.
  /// v10→v11: `user_feeds` (feeds do usuário: OPML, presets, URL) —
  /// sincroniza via CRDT; o catálogo estático `rssFeeds` continua valendo.
  /// v9→v10: preferências do cache offline (`offline_budget_mb`,
  /// `offline_unmetered_only`) — sincronizam como as demais prefs.
  /// v8→v9: `feed_rules` (regras de filtro do usuário: silenciar/destacar/
  /// score mínimo) — preferência do usuário, sincroniza via CRDT.
  /// v7→v8: agregação RSS agendada (manhã/noite) + `rss_articles` (itens
  /// agregados, conteúdo extraído para leitura no app e flag `saved`).
  /// v17→v18: preferência de visualização do feed (lista/cards) em
  /// `app_preferences.feed_view_mode`.
  static Future<void> _onUpgrade(dynamic db, int from, int to) async {
    if (from < 2) await _createAppPreferencesTable(db);
    if (from < 3) await _addFeedSourceColumns(db);
    if (from < 4) await _addTrueDarkColumn(db);
    if (from < 5) await _addHighContrastColumn(db);
    if (from < 6) await _addReaderColumns(db);
    if (from < 7) await _addRssCategoriesColumn(db);
    if (from < 8) await _addRssScheduleAndArticles(db);
    if (from < 9) await _createFeedRulesTable(db);
    if (from < 10) await _addOfflineColumns(db);
    if (from < 11) await _createUserFeedsTable(db);
    if (from < 12) await _addRssMediaColumns(db);
    if (from < 13) await _addLlmColumns(db);
    if (from < 14) await _createCollectionsTables(db);
    if (from < 15) await _addSharedColumn(db);
    if (from < 16) await _addTtsColumns(db);
    if (from < 17) await _addSourceAndImageColumns(db);
    if (from < 18) await _addFeedViewModeColumn(db);
  }

  static Future<void> _addRssScheduleAndArticles(dynamic db) async {
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN rss_morning_minutes '
      'INTEGER NOT NULL DEFAULT 420',
    );
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN rss_evening_minutes '
      'INTEGER NOT NULL DEFAULT 1140',
    );
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN rss_last_aggregation INTEGER',
    );
    await _createRssArticlesTable(db);
  }

  /// Itens RSS agregados (id = link). `content` guarda o texto extraído da
  /// matéria (leitura no app/offline); `saved` marca "ler depois" — itens
  /// salvos nunca são podados pela limpeza da agregação.
  static Future<void> _createRssArticlesTable(dynamic db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rss_articles (
        id TEXT NOT NULL PRIMARY KEY,
        category TEXT NOT NULL,
        source_name TEXT NOT NULL,
        title TEXT NOT NULL,
        published_at INTEGER,
        summary TEXT,
        fetched_at INTEGER NOT NULL,
        content TEXT,
        saved INTEGER NOT NULL DEFAULT 0,
        media_url TEXT,
        media_type TEXT,
        duration_seconds INTEGER,
        shared INTEGER NOT NULL DEFAULT 0,
        image_url TEXT
      )
    ''');
  }

  /// v16→v17: capa dos itens RSS, estado das fontes (desativadas/removidas)
  /// e prioridade de temas.
  static Future<void> _addSourceAndImageColumns(dynamic db) async {
    await _tryAddColumn(db, 'rss_articles', 'image_url TEXT');
    await _tryAddColumn(db, 'app_preferences', 'rss_sources TEXT');
    await _tryAddColumn(db, 'app_preferences', 'rss_priority TEXT');
  }

  static Future<void> _addTtsColumns(dynamic db) async {
    for (final ddl in const [
      "tts_engine TEXT NOT NULL DEFAULT 'system'",
      'tts_voice INTEGER NOT NULL DEFAULT 42',
      'tts_speed REAL NOT NULL DEFAULT 1.0',
      'tts_kokoro_ack INTEGER NOT NULL DEFAULT 0',
    ]) {
      await _tryAddColumn(db, 'app_preferences', ddl);
    }
  }

  static Future<void> _addSharedColumn(dynamic db) async {
    await _tryAddColumn(
      db,
      'rss_articles',
      'shared INTEGER NOT NULL DEFAULT 0',
    );
  }

  static Future<void> _createCollectionsTables(dynamic db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS collections (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS collection_items (
        id TEXT NOT NULL PRIMARY KEY,
        collection_id TEXT NOT NULL,
        source TEXT NOT NULL,
        item_id TEXT NOT NULL,
        title TEXT NOT NULL,
        url TEXT,
        added_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _addLlmColumns(dynamic db) async {
    for (final ddl in const [
      'llm_enabled INTEGER NOT NULL DEFAULT 0',
      'llm_privacy_ack INTEGER NOT NULL DEFAULT 0',
      "llm_base_url TEXT NOT NULL DEFAULT 'https://api.openai.com/v1'",
      "llm_model TEXT NOT NULL DEFAULT 'gpt-4o-mini'",
      "llm_interests TEXT NOT NULL DEFAULT ''",
      'llm_items_per_edition INTEGER NOT NULL DEFAULT 40',
      'llm_digest_auto INTEGER NOT NULL DEFAULT 0',
    ]) {
      await _tryAddColumn(db, 'app_preferences', ddl);
    }
  }

  static Future<void> _addRssMediaColumns(dynamic db) async {
    await _tryAddColumn(db, 'rss_articles', 'media_url TEXT');
    await _tryAddColumn(db, 'rss_articles', 'media_type TEXT');
    await _tryAddColumn(db, 'rss_articles', 'duration_seconds INTEGER');
  }

  /// ALTER idempotente: quando a tabela foi criada neste mesmo upgrade já com
  /// a coluna (CREATE TABLE da versão atual), o ALTER seria "duplicate column".
  static Future<void> _tryAddColumn(
    dynamic db,
    String table,
    String columnDdl,
  ) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnDdl');
    } catch (_) {}
  }

  static Future<void> _createUserFeedsTable(dynamic db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_feeds (
        id TEXT NOT NULL PRIMARY KEY,
        url TEXT NOT NULL,
        title TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'rss',
        category TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _addOfflineColumns(dynamic db) async {
    await _tryAddColumn(
      db,
      'app_preferences',
      'offline_budget_mb INTEGER NOT NULL DEFAULT 200',
    );
    await _tryAddColumn(
      db,
      'app_preferences',
      'offline_unmetered_only INTEGER NOT NULL DEFAULT 1',
    );
  }

  static Future<void> _createFeedRulesTable(dynamic db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS feed_rules (
        id TEXT NOT NULL PRIMARY KEY,
        kind TEXT NOT NULL,
        source TEXT,
        pattern TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _addRssCategoriesColumn(dynamic db) async {
    await db.execute(
      'ALTER TABLE app_preferences ADD COLUMN rss_categories TEXT',
    );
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

  static Future<void> _addFeedViewModeColumn(dynamic db) async {
    await db.execute(
      "ALTER TABLE app_preferences ADD COLUMN feed_view_mode "
      "TEXT NOT NULL DEFAULT 'list'",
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
        feed_view_mode TEXT NOT NULL DEFAULT 'list',
        reader_font_size REAL NOT NULL DEFAULT 16.0,
        reader_mono_font INTEGER NOT NULL DEFAULT 0,
        rss_categories TEXT,
        rss_morning_minutes INTEGER NOT NULL DEFAULT 420,
        rss_evening_minutes INTEGER NOT NULL DEFAULT 1140,
        rss_last_aggregation INTEGER,
        offline_budget_mb INTEGER NOT NULL DEFAULT 200,
        offline_unmetered_only INTEGER NOT NULL DEFAULT 1,
        llm_enabled INTEGER NOT NULL DEFAULT 0,
        llm_privacy_ack INTEGER NOT NULL DEFAULT 0,
        llm_base_url TEXT NOT NULL DEFAULT 'https://api.openai.com/v1',
        llm_model TEXT NOT NULL DEFAULT 'gpt-4o-mini',
        llm_interests TEXT NOT NULL DEFAULT '',
        llm_items_per_edition INTEGER NOT NULL DEFAULT 40,
        llm_digest_auto INTEGER NOT NULL DEFAULT 0,
        tts_engine TEXT NOT NULL DEFAULT 'system',
        tts_voice INTEGER NOT NULL DEFAULT 42,
        tts_speed REAL NOT NULL DEFAULT 1.0,
        tts_kokoro_ack INTEGER NOT NULL DEFAULT 0,
        rss_sources TEXT,
        rss_priority TEXT
      )
    ''');
  }

  /// Abre o banco persistente, cifrado em repouso fora da Web (SQLCipher,
  /// SPEC §10.5) — a chave vem do storage seguro da plataforma via
  /// [DatabaseCipherKeyManager], nunca de texto plano no disco.
  static Future<AppDatabase> open({String fileName = 'dl_news.db'}) async {
    if (kIsWeb) {
      final crdt = await CipheredSqliteCrdt.openWeb(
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
    for (final table in const [
      'feed_rules',
      'user_feeds',
      'collection_items',
      'collections',
    ]) {
      await crdt.execute('DELETE FROM $table', []);
    }
  }

  Future<void> close() => _close();
}

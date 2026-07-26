import 'dart:io';

import 'package:convert/convert.dart';
import 'package:sqlite_crdt/sqlite_crdt.dart';

import '../ciphered_sqlite_crdt.dart';
import 'hidden_vault_paths.dart';

/// Banco oculto do chat (SPEC do disfarce, Fase D): arquivo SQLCipher
/// **separado** do banco do disfarce (`AppDatabase`), não tabelas extras
/// no mesmo arquivo — é o que garante que, sem a chave certa, os bytes no
/// disco são indistinguíveis de aleatório, não apenas uma tela escondida
/// atrás de um `if`. Nome de arquivo neutro (`hidden_vault_paths.dart`).
///
/// Usa o mesmo `sql_crdt` (via [CipheredSqliteCrdt]) do banco visível —
/// tombstone/HLC por linha continuam fazendo sentido aqui (edição/remoção
/// de mensagens), mas isto NÃO inclui sincronizar o baú entre os próprios
/// dispositivos do usuário — só a Fase E (NIP-17) aplica mensagens
/// recebidas de outra pessoa neste banco. Sincronizar o baú entre
/// dispositivos próprios fica como melhoria futura.
class HiddenDatabase {
  HiddenDatabase._(this.crdt);

  final CipheredSqliteCrdt crdt;

  static const _schemaVersion = 4;

  static Future<void> _onCreate(dynamic db, int version) async {
    await db.execute('''
      CREATE TABLE chat_threads (
        id TEXT NOT NULL PRIMARY KEY,
        participant_pubkeys_json TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE chat_messages (
        id TEXT NOT NULL PRIMARY KEY,
        thread_id TEXT NOT NULL,
        sender_pubkey TEXT NOT NULL,
        body TEXT NOT NULL,
        sent_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE chat_contacts (
        pubkey TEXT NOT NULL PRIMARY KEY,
        alias TEXT NOT NULL
      )
    ''');
    await _createMessagesIndex(db);
    await _createVaultLockSettingsTable(db);
  }

  /// Sem este índice, `watchMessages` (`WHERE thread_id = ?`) faz full scan
  /// de `chat_messages` a cada emissão do `watch`, e a subconsulta correlata
  /// `MAX(sent_at)` de `watchThreads` faz um scan por thread — ambos
  /// degradam linearmente com o volume de mensagens. A ordem `(thread_id,
  /// sent_at)` serve tanto o filtro por thread quanto o `MAX`/`ORDER BY
  /// sent_at`. `IF NOT EXISTS` porque a v3→v4 pode chamar isto num banco que
  /// já tem as tabelas.
  static Future<void> _createMessagesIndex(dynamic db) async {
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_chat_messages_thread_sent
        ON chat_messages (thread_id, sent_at)
    ''');
  }

  /// v1→v2: preferências de timeout de auto-bloqueio do modo seguro — vivem
  /// aqui (cifradas, dentro do baú), nunca no `AppDatabase` do disfarce, para
  /// não deixar rastro de que existe um "modo seguro" configurável.
  /// v2→v3: adiciona coluna aggressive_lock para controlar fechamento automático
  /// ao perder foco.
  /// v3→v4: índice de `chat_messages(thread_id, sent_at)` (performance de
  /// `watchMessages`/`watchThreads`).
  static Future<void> _onUpgrade(dynamic db, int from, int to) async {
    if (from < 2) await _createVaultLockSettingsTable(db);
    if (from < 3) {
      await db.execute(
          'ALTER TABLE vault_lock_settings ADD COLUMN aggressive_lock INTEGER NOT NULL DEFAULT 1');
    }
    if (from < 4) await _createMessagesIndex(db);
  }

  static Future<void> _createVaultLockSettingsTable(dynamic db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vault_lock_settings (
        id TEXT NOT NULL PRIMARY KEY,
        mode TEXT NOT NULL DEFAULT 'inactivity',
        timeout_seconds INTEGER NOT NULL DEFAULT 120,
        aggressive_lock INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  /// Abre o baú se o arquivo já existir — nunca cria um novo aqui (isso é
  /// [setup]), para não haver como uma tentativa de desbloqueio qualquer
  /// "criar sozinha" um baú vazio (o que tornaria qualquer sequência
  /// "certa" na primeira vez que fosse tentada). Retorna `null` se o
  /// arquivo não existe ou se [cipherKeyHex] está errada — de propósito,
  /// sem distinguir os dois casos para quem chama.
  static Future<HiddenDatabase?> tryOpen({
    required List<int> cipherKey,
    String? path,
  }) async {
    path ??= await hiddenDatabasePath();
    if (!File(path).existsSync()) return null;

    try {
      final crdt = await CipheredSqliteCrdt.open(
        path,
        cipherKeyHex: hex.encode(cipherKey),
        version: _schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
      return HiddenDatabase._(crdt);
    } on Object {
      return null;
    }
  }

  /// Cria o baú pela primeira vez — chamado uma única vez pelo fluxo de
  /// configuração da sequência secreta (Fase F), nunca implicitamente por
  /// uma tentativa de desbloqueio comum.
  static Future<HiddenDatabase> setup({
    required List<int> cipherKey,
    String? path,
  }) async {
    path ??= await hiddenDatabasePath();
    final crdt = await CipheredSqliteCrdt.open(
      path,
      cipherKeyHex: hex.encode(cipherKey),
      version: _schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return HiddenDatabase._(crdt);
  }

  Future<CrdtChangeset> changeset({Hlc? modifiedAfter}) =>
      crdt.getChangeset(modifiedAfter: modifiedAfter);

  Future<void> merge(CrdtChangeset changeset) => crdt.merge(changeset);

  Future<void> close() => crdt.close();
}

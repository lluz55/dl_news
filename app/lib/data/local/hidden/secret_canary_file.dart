import 'dart:io';

import 'package:convert/convert.dart';

import '../ciphered_sqlite_crdt.dart';

/// Lógica comum de "canário" (SPEC do disfarce): um arquivo SQLCipher
/// minúsculo cuja chave é a derivação de uma sequência secreta — testar se
/// ele abre com uma chave candidata é o único "teste de acerto" daquela
/// sequência (pânico, saída rápida…). Nunca compara a sequência em si, só
/// tenta abrir algo cifrado com a chave derivada. Extraído para não
/// duplicar a mesma lógica de abrir/criar entre [PanicCanary] e
/// `ExitCanary` — cada um só decide o próprio caminho de arquivo (nome
/// neutro, ver `hidden_vault_paths.dart`) e delega aqui.
class SecretCanaryFile {
  static Future<void> _onCreate(dynamic db, int version) async {
    await db.execute('''
      CREATE TABLE canary (
        id TEXT NOT NULL PRIMARY KEY,
        value INTEGER NOT NULL
      )
    ''');
  }

  /// Retorna `true` só se o arquivo existir E abrir com [cipherKey] — os
  /// dois casos de falha (arquivo não existe / chave errada) não são
  /// distinguidos para quem chama, de propósito.
  static Future<bool> tryOpen({
    required List<int> cipherKey,
    required String path,
  }) async {
    if (!File(path).existsSync()) return false;

    try {
      final crdt = await CipheredSqliteCrdt.open(
        path,
        cipherKeyHex: hex.encode(cipherKey),
        version: 1,
        onCreate: _onCreate,
      );
      await crdt.close();
      return true;
    } on Object {
      return false;
    }
  }

  /// Cria o canário pela primeira vez — chamado uma única vez pelo fluxo de
  /// configuração da sequência correspondente (Fase F).
  static Future<void> setup({
    required List<int> cipherKey,
    required String path,
  }) async {
    final crdt = await CipheredSqliteCrdt.open(
      path,
      cipherKeyHex: hex.encode(cipherKey),
      version: 1,
      onCreate: _onCreate,
    );
    await crdt.execute("INSERT INTO canary (id, value) VALUES ('c', 1)");
    await crdt.close();
  }
}

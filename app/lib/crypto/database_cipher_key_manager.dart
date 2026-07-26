import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Gestão da chave de cifra do banco local (SQLCipher, SPEC §10.5) —
/// deliberadamente separada da chave Nostr ([KeyManager]): são propósitos
/// diferentes (cifra em repouso do SQLite vs. identidade/cifra de rede), e
/// reusar uma única chave para os dois aumentaria o raio de um vazamento.
/// Web não tem esta classe: cifra em repouso lá é TODO (depende de um
/// backend de storage local próprio para Web, ver `app_database.dart`).
class DatabaseCipherKeyManager {
  DatabaseCipherKeyManager({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions.defaultOptions,
              lOptions: LinuxOptions.defaultOptions,
            );

  final FlutterSecureStorage _storage;
  static const _storageKey = 'db_cipher_key';

  /// Carrega a chave existente ou gera e persiste uma nova: 32 bytes
  /// aleatórios (CSPRNG do SO via `Random.secure()`), hex-encoded — formato
  /// esperado pela forma de chave "crua" do SQLCipher (`PRAGMA key =
  /// "x'<64 hex chars>'"`), que pula a derivação PBKDF2 própria do
  /// SQLCipher já que a chave aqui já tem entropia suficiente.
  Future<String> loadOrCreate() async {
    final existing = await _storage.read(key: _storageKey);
    if (existing != null) return existing;

    final key = _generateHexKey();
    await _storage.write(key: _storageKey, value: key);
    return key;
  }

  Future<void> clear() => _storage.delete(key: _storageKey);

  String _generateHexKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

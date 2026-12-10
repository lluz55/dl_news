import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/llm/llm_models.dart';

/// Chave da API da LLM no storage seguro da plataforma (mesmo tratamento de
/// segredo da chave Nostr — SPEC §10.1). Nunca vai para SQLite/sync/log.
class SecureLlmKeyStore implements LlmKeyStore {
  SecureLlmKeyStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'llm_api_key';

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String? key) async {
    if (key == null || key.trim().isEmpty) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: key.trim());
    }
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Parâmetros do Argon2id deliberadamente caros: a defesa contra força
/// bruta offline de uma sequência curta não é "3 tentativas e bloqueia"
/// (não há como impor isso com o arquivo do dispositivo em mãos) — é o
/// custo computacional de cada tentativa. ~64 MiB/4 iterações fica na casa
/// de algumas centenas de ms por tentativa em hardware comum, sem tornar
/// o desbloqueio legítimo perceptivelmente lento.
final _argon2id = Argon2id(
  parallelism: 2,
  memory: 64 * 1024,
  iterations: 4,
  hashLength: 32,
);

class _Argon2Params {
  const _Argon2Params(this.material, this.salt);
  final List<int> material;
  final List<int> salt;
}

/// Roda em isolate via [compute] (ver [VaultKeyDerivation._derive]) —
/// função de nível superior de propósito, `compute` exige isso.
Future<List<int>> _computeArgon2(_Argon2Params params) async {
  final secretKey = await _argon2id.deriveKey(
    secretKey: SecretKey(params.material),
    nonce: params.salt,
  );
  return secretKey.extractBytes();
}

/// Storage seguro chave-valor mínimo — abstraído de `FlutterSecureStorage`
/// só para permitir um dublê em memória nos testes de [VaultKeyDerivation]
/// (o mesmo motivo por trás do `channelFactory` injetável em `RelayPool`).
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  const FlutterSecureKeyValueStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions.defaultOptions,
              lOptions: LinuxOptions.defaultOptions,
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Deriva as chaves candidatas do baú oculto (SPEC do disfarce, Fase D) a
/// partir do material de uma sequência secreta capturada — nunca compara a
/// sequência com nada guardado; a única forma de "validar" uma tentativa é
/// tentar abrir algo cifrado com a chave derivada (Fase D).
///
/// Duas sequências independentes (revelação normal vs. coação) derivam de
/// dois salts independentes, gerados na primeira execução e guardados no
/// mesmo storage seguro já usado por `KeyManager`/`DatabaseCipherKeyManager`
/// — nomes de chave neutros (nunca `"vault_salt"`/`"panic"`), para não
/// facilitar um grep trivial numa engenharia reversa.
class VaultKeyDerivation {
  VaultKeyDerivation({SecureKeyValueStore? storage})
      : _storage = storage ?? const FlutterSecureKeyValueStore();

  final SecureKeyValueStore _storage;

  static const _revealSaltStorageKey = 'aux_data_a';
  static const _panicSaltStorageKey = 'aux_data_b';

  Future<List<int>> deriveRevealKey(List<int> sequenceMaterial) =>
      _derive(sequenceMaterial, _revealSaltStorageKey);

  Future<List<int>> derivePanicKey(List<int> sequenceMaterial) =>
      _derive(sequenceMaterial, _panicSaltStorageKey);

  /// Parte do wipe de pânico (Fase D, `panic_wipe.dart`): sem os salts, os
  /// segredos nunca mais podem ser derivados de novo — mesmo que alguém
  /// descubra a sequência exata depois.
  Future<void> clearSalts() async {
    await _storage.delete(_revealSaltStorageKey);
    await _storage.delete(_panicSaltStorageKey);
  }

  Future<List<int>> _derive(
    List<int> sequenceMaterial,
    String saltStorageKey,
  ) async {
    // I/O de secure storage só funciona no isolate principal — por isso o
    // salt é lido/gerado aqui fora, e só o cálculo puro (CPU-bound) do
    // Argon2id vai para o isolate de fundo via `compute`.
    final salt = await _loadOrCreateSalt(saltStorageKey);
    return compute(_computeArgon2, _Argon2Params(sequenceMaterial, salt));
  }

  Future<List<int>> _loadOrCreateSalt(String storageKey) async {
    final existing = await _storage.read(storageKey);
    if (existing != null) return base64Decode(existing);

    final salt = _randomBytes(16);
    await _storage.write(storageKey, base64Encode(salt));
    return salt;
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }
}

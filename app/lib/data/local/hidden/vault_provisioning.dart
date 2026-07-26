import 'dart:io';

import '../../../crypto/secret_trigger/vault_key_derivation.dart';
import 'hidden_database.dart';
import 'hidden_vault_paths.dart';
import 'panic_canary.dart';
import 'panic_wipe.dart' show PanicWipe;

/// Configuração inicial do baú oculto e do canário de pânico — a peça que
/// faltava para o gatilho secreto (`VaultUnlockController`) ter algo para
/// abrir: sem isto, nenhuma sequência de toques/teclas jamais entra em modo
/// seguro, porque `HiddenDatabase.tryOpen`/`PanicCanary.tryOpen` nunca criam
/// os arquivos sozinhos (de propósito — ver `hidden_database.dart`).
///
/// Reversa de [PanicWipe] (`panic_wipe.dart`): aqui os arquivos nascem, lá
/// são destruídos.
class VaultProvisioning {
  VaultProvisioning({VaultKeyDerivation? keyDerivation})
      : _keyDerivation = keyDerivation ?? VaultKeyDerivation();

  final VaultKeyDerivation _keyDerivation;

  /// `true` se o baú já foi configurado — checagem só de existência de
  /// arquivo, sem tentar abrir nada (não precisa de nenhuma chave).
  static Future<bool> isConfigured({String? path}) async {
    path ??= await hiddenDatabasePath();
    return File(path).existsSync();
  }

  /// Deriva as duas chaves (reveal e panic) e cria os dois arquivos.
  Future<void> setup({
    required List<int> revealSequenceMaterial,
    required List<int> panicSequenceMaterial,
    String? hiddenDbPath,
    String? canaryPath,
  }) async {
    final revealKey = await _keyDerivation.deriveRevealKey(
      revealSequenceMaterial,
    );
    final panicKey = await _keyDerivation.derivePanicKey(panicSequenceMaterial);

    final database = await HiddenDatabase.setup(
      cipherKey: revealKey,
      path: hiddenDbPath,
    );
    await database.close();
    await PanicCanary.setup(cipherKey: panicKey, path: canaryPath);
  }
}

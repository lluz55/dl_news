import 'hidden_vault_paths.dart';
import 'secret_canary_file.dart';

/// Canário de pânico (SPEC do disfarce, Fase D): um arquivo SQLCipher
/// minúsculo, próprio, cuja chave é a derivação da sequência de coação —
/// testar se ele abre com uma chave candidata é o único "teste de acerto"
/// da sequência de pânico, do mesmo jeito que abrir [HiddenDatabase] é o
/// teste da sequência de revelação. Nunca compara a sequência em si. Só um
/// wrapper de caminho fixo sobre [SecretCanaryFile] (mesma lógica de
/// abrir/criar usada por `ExitCanary`).
class PanicCanary {
  /// Retorna `true` só se o arquivo existir E abrir com [cipherKey] — os
  /// dois casos de falha (arquivo não existe / chave errada) não são
  /// distinguidos para quem chama.
  static Future<bool> tryOpen({
    required List<int> cipherKey,
    String? path,
  }) async {
    return SecretCanaryFile.tryOpen(
      cipherKey: cipherKey,
      path: path ?? await panicCanaryPath(),
    );
  }

  /// Cria o canário pela primeira vez — chamado uma única vez pelo fluxo
  /// de configuração da sequência de coação (Fase F).
  static Future<void> setup({
    required List<int> cipherKey,
    String? path,
  }) async {
    await SecretCanaryFile.setup(
      cipherKey: cipherKey,
      path: path ?? await panicCanaryPath(),
    );
  }
}

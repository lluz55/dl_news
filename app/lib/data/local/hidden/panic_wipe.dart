import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../../crypto/secret_trigger/vault_key_derivation.dart';
import 'hidden_vault_paths.dart';

/// Ação de pânico (SPEC do disfarce — decidido: wipe físico irrecuperável,
/// não "mostrar baú vazio"). Sobrescreve os bytes do baú oculto e do
/// canário antes de apagar, e destrói os dois salts (sem eles, os dois
/// segredos nunca mais podem ser re-derivados, mesmo que a sequência exata
/// seja descoberta depois).
///
/// Limite honesto: em SSDs com wear-leveling, o bloco físico sobrescrito
/// pelo app pode não ser o mesmo bloco que guardava os dados originais (o
/// firmware do SSD remapeia blocos "gastos" de forma transparente ao SO) —
/// isto reduz mas não elimina o risco de recuperação forense. É a melhor
/// garantia possível a partir de um app comum, sem acesso a comandos de
/// apagamento seguro específicos do hardware/firmware.
class PanicWipe {
  PanicWipe({VaultKeyDerivation? keyDerivation})
      : _keyDerivation = keyDerivation ?? VaultKeyDerivation();

  final VaultKeyDerivation _keyDerivation;

  Future<void> wipe({String? hiddenDbPath, String? canaryPath}) async {
    await Future.wait([
      _secureDelete(hiddenDbPath ?? await hiddenDatabasePath()),
      _secureDelete(canaryPath ?? await panicCanaryPath()),
    ]);
    await _keyDerivation.clearSalts();
  }

  Future<void> _secureDelete(String path) async {
    final file = File(path);
    if (!file.existsSync()) return;

    final length = file.lengthSync();
    final random = Random.secure();
    final garbage = Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
    await file.writeAsBytes(garbage, flush: true);
    await file.delete();
  }
}

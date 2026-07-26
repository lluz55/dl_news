import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Codificação canônica e determinística de uma sequência de teclas em
/// bytes, para servir de material de entrada da derivação de chave
/// (`vault_key_derivation.dart`). 8 bytes por tecla (big-endian) — mais que
/// suficiente para o `keyId` de qualquer [LogicalKeyboardKey].
Uint8List encodeKeySequence(List<LogicalKeyboardKey> keys) {
  final bytes = ByteData(keys.length * 8);
  for (var i = 0; i < keys.length; i++) {
    bytes.setUint64(i * 8, keys[i].keyId, Endian.big);
  }
  return bytes.buffer.asUint8List();
}

/// Codifica uma sequência de índices de pontos (0-8) de um padrão 3×3.
/// 1 byte por ponto — cada valor cabe em u8.
Uint8List encodePatternSequence(List<int> dots) =>
    Uint8List.fromList(dots.map((d) => d).toList(growable: false));

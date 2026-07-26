import 'package:nostr/nostr.dart' as nostr;

/// Aceita tanto hex (64 chars) quanto `npub1...` (NIP-19) — o mesmo tipo de
/// flexibilidade que `nostr.Keys` já dá para chaves secretas (hex ou
/// `nsec`). Retorna `null` para entrada inválida em vez de lançar, para a
/// UI poder mostrar um erro de validação comum.
String? decodePublicKeyInput(String input) {
  final trimmed = input.trim();
  if (RegExp(r'^[0-9A-Fa-f]{64}$').hasMatch(trimmed)) {
    return trimmed.toLowerCase();
  }

  try {
    final decoded = nostr.Bech32Entity.decode(payload: trimmed);
    if (decoded.prefix != nostr.Nip19Prefix.npub) return null;
    return decoded.data;
  } on Object {
    return null;
  }
}

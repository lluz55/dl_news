import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import 'key_manager.dart';
import 'nip07_signer.dart';
import 'nostr_signer.dart';

/// [KeyManager] real por padrão — sobrescrito em testes com um storage
/// falso (mesmo motivo do `channelFactory` de `RelayPool`), nunca em
/// produção. Fala com o storage seguro da plataforma (SPEC §10.1).
final keyManagerProvider = Provider<KeyManager>((ref) => KeyManager());

/// Identidade Nostr do dono, em escopo raiz — a mesma chave que o baú
/// oculto reaproveita (`ownNostrKeysProvider` do chat é esta chave, só que
/// sobrescrita no escopo do baú). É a identidade **e** a chave de cifra do
/// sync do mesmo dono (SPEC §7.2: auto-cifra NIP-44 com a própria pubkey).
///
/// Carrega preguiçosamente do [KeyManager] (gera na primeira vez). Na Web
/// isto **lança** `UnsupportedError`: o app nunca guarda a chave no
/// navegador — o sync usa [ownSignerProvider] (NIP-07 na Web).
final ownKeysProvider = FutureProvider<nostr.Keys>(
  (ref) => ref.watch(keyManagerProvider).loadOrCreate(),
);

/// Quem assina/cifra o sync do dono (SPEC §10.1): chave local fora da Web,
/// extensão NIP-07 na Web. `null` = sem identidade (Web sem extensão com
/// NIP-44) — o sync fica desligado em silêncio, não é erro de UX.
final ownSignerProvider = FutureProvider<NostrSigner?>((ref) async {
  if (kIsWeb) return connectNip07Signer();
  return LocalKeySigner(await ref.watch(ownKeysProvider.future));
});

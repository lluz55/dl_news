import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import 'key_manager.dart';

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
/// navegador (NIP-07/NIP-46, ainda pendentes — ver TODO em [KeyManager]),
/// então quem depende disto (o driver de sync) trata a ausência como
/// "sync desligado" em vez de erro.
final ownKeysProvider = FutureProvider<nostr.Keys>(
  (ref) => ref.watch(keyManagerProvider).loadOrCreate(),
);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import '../crash_logging.dart';
import '../crypto/dev_config.dart';
import '../crypto/providers.dart';
import '../data/providers.dart';
import 'dev_ping_engine.dart';
import 'nostr/relay_pool.dart';
import 'sync_engine.dart';

/// Uma única instância de [RelayPool] por processo, pensada para ser
/// compartilhada entre o sync do domínio visível e qualquer sync oculto que
/// venha a existir — diferenciados só pelo `kind` do evento Nostr sobre a
/// MESMA conexão WebSocket, para que o tráfego de rede não denuncie a
/// existência de um canal separado.
///
/// Constrói a partir do primeiro valor da lista de relays configurada
/// (`relaySettingsRepositoryProvider`). Mudar a lista de relays depois de
/// conectado não reconecta a quente hoje — é uma melhoria futura, não uma
/// garantia atual deste provider.
final relayPoolProvider = FutureProvider<RelayPool>((ref) async {
  final relayUrls =
      await ref.watch(relaySettingsRepositoryProvider).watchRelays().first;
  final pool = RelayPool(relayUrls);
  await pool.connect();
  ref.onDispose(() => pool.close());
  return pool;
});

/// [SyncEngine] construído sobre o [relayPoolProvider] e o
/// [appDatabaseProvider] compartilhados — não gerencia o ciclo de vida da
/// conexão (isso é do [relayPoolProvider]).
final syncEngineProvider = FutureProvider<SyncEngine>((ref) async {
  final relayPool = await ref.watch(relayPoolProvider.future);
  final database = ref.watch(appDatabaseProvider);
  return SyncEngine(database: database, relayPool: relayPool);
});

/// Liga a sincronização entre os dispositivos do mesmo dono (SPEC §7.2) e a
/// mantém viva enquanto for observado — ler este provider uma vez numa tela
/// raiz (ver `StoriesScreen`) é o suficiente, mesmo padrão do
/// `chatIncomingWatcherProvider` do baú.
///
/// Sequência: bootstrap (`pull`: último snapshot + changesets do próprio
/// pubkey) → um `push` inicial (publica mudanças locais feitas offline, ex.:
/// tema/relays editados sem rede) → subscrição de deltas em tempo real
/// (`watchRemoteChanges`) para receber o que os outros dispositivos do dono
/// publicarem daqui pra frente.
///
/// Todos os eventos usam a **própria** chave como par NIP-44 (auto-cifra):
/// nenhum outro dono decifra, e cada dispositivo do dono decifra tudo.
final deviceSyncProvider = FutureProvider<void>((ref) async {
  // Sem identidade local não há como cifrar/assinar o próprio changeset —
  // é o caso da Web hoje (NIP-07/46 pendentes, `KeyManager` lança). Nesse
  // caso o sync fica desligado em silêncio, não é um erro de UX.
  final nostr.Keys keys;
  try {
    keys = await ref.watch(ownKeysProvider.future);
  } on UnsupportedError {
    return;
  }
  final engine = await ref.watch(syncEngineProvider.future);

  await engine.pull(secretKeyHex: keys.secret, publicKeyHex: keys.public);
  await engine.push(secretKeyHex: keys.secret, publicKeyHex: keys.public);

  final subscription = engine
      .watchRemoteChanges(secretKeyHex: keys.secret, publicKeyHex: keys.public)
      .listen(
        (_) {},
        onError: (Object e, StackTrace st) =>
            CrashLogger.instance.log(e, st, context: 'deviceSync'),
      );
  ref.onDispose(subscription.cancel);
});

/// Carregado de `~/.config/dl-news/dev_config.json` — pode ser
/// sobrescrito em testes. Sobrescrito em `main()` com a instância já
/// carregada (lê do disco antes de `runApp`).
final devConfigProvider = Provider<DevConfig?>((ref) => null);

/// [DevPingEngine] que escuta pings/updates do desenvolvedor. Só ativo
/// quando [devConfigProvider] retorna uma config válida e o usuário tem
/// chave própria (mesma guarda do [deviceSyncProvider]).
final devPingEngineProvider = Provider<DevPingEngine?>((ref) {
  final config = ref.watch(devConfigProvider);
  if (config == null) return null;
  final pool = ref.watch(relayPoolProvider).asData?.value;
  if (pool == null) return null;
  return DevPingEngine(relayPool: pool, devConfig: config);
});

/// Stream dos updates recebidos do dev. Exibe badge na nav quando há update
/// não lido.
final devUpdateStreamProvider = StreamProvider<DevUpdate?>((ref) {
  final engine = ref.watch(devPingEngineProvider);
  if (engine == null) return const Stream.empty();
  return engine.updates.map((u) => u).cast<DevUpdate?>();
});

/// 1 se há update não lido, 0 caso contrário — lido pelo badge da nav.
final devUpdateBadgeProvider = StateProvider<int>((ref) => 0);

/// Mantém o [DevPingEngine] vivo enquanto observado. Segue o mesmo padrão
/// do [deviceSyncProvider]: lê as chaves do usuário, inicia a escuta de
/// pings, e faz cleanup no dispose.
final devPingWatcherProvider = FutureProvider<void>((ref) async {
  final config = ref.watch(devConfigProvider);
  if (config == null) return;

  final nostr.Keys keys;
  try {
    keys = await ref.watch(ownKeysProvider.future);
  } on UnsupportedError {
    return;
  }

  final engine = ref.watch(devPingEngineProvider);
  if (engine == null) return;

  engine.start(ownSecretKey: keys.secret, ownPublicKey: keys.public);

  // Marca como lido quando o badge for consumido (cleared manualmente).
  final badgeSub = engine.updates.listen((_) {
    ref.read(devUpdateBadgeProvider.notifier).state = 1;
  });
  ref.onDispose(() {
    engine.stop();
    badgeSub.cancel();
  });
});

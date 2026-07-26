import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nostr/nostr.dart' as nostr;

import '../../crash_logging.dart';
import '../../data/local/hidden/chat_local_repository.dart';
import '../../data/local/hidden/hidden_database.dart';
import '../../data/local/hidden/vault_lock_settings_local_repository.dart';
import '../../sync/chat_sync_engine.dart';
import '../../sync/providers.dart';
import 'chat_contact.dart';
import 'chat_message.dart';
import 'chat_repository.dart';
import 'chat_thread.dart';
import 'vault_lock_settings.dart';

/// Sobrescrito quando o baú é desbloqueado (Fase F, gatilho secreto) — sem
/// override, qualquer leitura destes dois providers é um bug (algo tentou
/// acessar o chat oculto fora do fluxo de revelação).
final hiddenDatabaseProvider = Provider<HiddenDatabase>(
  (ref) => throw UnimplementedError(
    'hiddenDatabaseProvider só existe depois do baú ser desbloqueado (Fase F)',
  ),
);

final ownNostrKeysProvider = Provider<nostr.Keys>(
  (ref) => throw UnimplementedError(
    'ownNostrKeysProvider deve ser sobrescrito com as chaves do KeyManager',
  ),
);

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatLocalRepository(
    ref.watch(hiddenDatabaseProvider),
    ownPubkey: ref.watch(ownNostrKeysProvider).public,
  ),
  // Os dois só existem sobrescritos no `ProviderScope` aninhado que
  // `main.dart` cria ao desbloquear o baú — sem declarar isso aqui, o
  // Riverpod não tem como saber que este provider também precisa ser
  // resolvido dentro daquele escopo (e não do container raiz), e lança em
  // runtime ("Tried to read ... from a place where one of its
  // dependencies were overridden but the provider is not").
  dependencies: [hiddenDatabaseProvider, ownNostrKeysProvider],
);

/// Reaproveita o [relayPoolProvider] compartilhado (`sync/providers.dart`)
/// — mesma conexão WebSocket do disfarce, só o `kind` do evento diferencia
/// o tráfego (SPEC do disfarce).
final chatSyncEngineProvider = FutureProvider<ChatSyncEngine>((ref) async {
  final relayPool = await ref.watch(relayPoolProvider.future);
  return ChatSyncEngine(
    relayPool: relayPool,
    repository: ref.watch(chatRepositoryProvider),
  );
}, dependencies: [chatRepositoryProvider]);

/// Mantém `ChatSyncEngine.watchIncoming` rodando em segundo plano enquanto
/// o baú estiver aberto — ler este provider uma vez (ex.: na tela raiz do
/// chat) é o suficiente para "ligar" o recebimento de mensagens.
final chatIncomingWatcherProvider = FutureProvider<void>((ref) async {
  final engine = await ref.watch(chatSyncEngineProvider.future);
  final keys = ref.watch(ownNostrKeysProvider);
  final subscription = engine
      .watchIncoming(ownSecretKey: keys.secret, ownPublicKey: keys.public)
      .listen(
        (_) {},
        onError: (Object e, StackTrace st) =>
            CrashLogger.instance.log(e, st, context: 'chatIncoming'),
      );
  ref.onDispose(subscription.cancel);
}, dependencies: [chatSyncEngineProvider, ownNostrKeysProvider]);

final chatContactsProvider = StreamProvider<List<ChatContact>>(
  (ref) => ref.watch(chatRepositoryProvider).watchContacts(),
  dependencies: [chatRepositoryProvider],
);

final chatThreadsProvider = StreamProvider<List<ChatThread>>(
  (ref) => ref.watch(chatRepositoryProvider).watchThreads(),
  dependencies: [chatRepositoryProvider],
);

final chatMessagesProvider = StreamProvider.family<List<ChatMessage>, String>(
  (ref, threadId) => ref.watch(chatRepositoryProvider).watchMessages(threadId),
  dependencies: [chatRepositoryProvider],
);

/// Timeout de auto-bloqueio do modo seguro (contínuo x inatividade) — vive
/// dentro do baú (ver `vault_lock_settings.dart`), por isso depende do
/// mesmo `hiddenDatabaseProvider` sobrescrito ao desbloquear.
final vaultLockSettingsRepositoryProvider =
    Provider<VaultLockSettingsRepository>(
  (ref) => VaultLockSettingsLocalRepository(ref.watch(hiddenDatabaseProvider)),
  dependencies: [hiddenDatabaseProvider],
);

final vaultLockSettingsProvider = StreamProvider<VaultLockSettings>(
  (ref) =>
      ref.watch(vaultLockSettingsRepositoryProvider).watchVaultLockSettings(),
  dependencies: [vaultLockSettingsRepositoryProvider],
);

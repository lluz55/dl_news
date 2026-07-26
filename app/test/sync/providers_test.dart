import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/crypto/key_manager.dart';
import 'package:dl_news/crypto/providers.dart';
import 'package:dl_news/data/local/app_database.dart';
import 'package:dl_news/data/local/relay_settings_local_repository.dart';
import 'package:dl_news/data/providers.dart';
import 'package:dl_news/sync/nostr/relay_pool.dart';
import 'package:dl_news/sync/providers.dart';
import 'package:dl_news/sync/sync_engine.dart';

/// Sem chave local (Web): `loadOrCreate` lança e o driver de sync desliga
/// sem sequer tentar conectar a um relay.
class _WebKeyManager extends KeyManager {
  @override
  Future<nostr.Keys> loadOrCreate() async => throw UnsupportedError('web');
}

void main() {
  late AppDatabase database;
  late ProviderContainer container;

  setUp(() async {
    database = await AppDatabase.openInMemory();
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  test('relayPoolProvider constrói e conecta um único RelayPool', () async {
    final pool = await container.read(relayPoolProvider.future);
    expect(pool, isA<RelayPool>());

    // Ler de novo não reconstrói (mesma instância) — condição para o pool
    // ser realmente compartilhado entre consumidores diferentes.
    final poolAgain = await container.read(relayPoolProvider.future);
    expect(identical(pool, poolAgain), isTrue);
  });

  test(
    'relayPoolProvider usa os relays padrão quando nada foi configurado',
    () async {
      final pool = await container.read(relayPoolProvider.future);
      expect(pool.relayUrls, defaultRelayUrls);
    },
  );

  test(
    'syncEngineProvider constrói um SyncEngine sobre o pool compartilhado',
    () async {
      final engine = await container.read(syncEngineProvider.future);
      expect(engine, isA<SyncEngine>());
    },
  );

  test(
      'deviceSyncProvider desliga sem conectar a relay quando não há chave '
      'local (Web)', () async {
    final webContainer = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        keyManagerProvider.overrideWithValue(_WebKeyManager()),
        // Se o driver tentasse usar o pool, isto o entregaria — mas o
        // caminho da Web deve retornar antes de tocar no relay. Falharíamos
        // aqui de propósito se ele tentasse conectar de verdade.
        relayPoolProvider.overrideWith(
          (ref) async => throw StateError('não deveria conectar na Web'),
        ),
      ],
    );
    addTearDown(webContainer.dispose);

    await expectLater(webContainer.read(deviceSyncProvider.future), completes);
  });
}

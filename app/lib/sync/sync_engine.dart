import 'dart:async';
import 'dart:developer' as developer;

import 'package:nostr/nostr.dart' as nostr;
import 'package:sqlite_crdt/sqlite_crdt.dart' show Hlc;

import '../data/local/app_database.dart';
import 'changeset_codec.dart';
import 'event_verifier.dart';
import 'nip44_cipher.dart';
import 'nostr/kinds.dart';
import 'nostr/relay_pool.dart';
import 'proto/changeset.pb.dart' as proto;

/// Motor de sincronização (SPEC §7.2): traduz changesets/snapshots locais
/// em eventos Nostr cifrados e vice-versa. Roda em segundo plano — a UI
/// nunca depende dele para responder (ver knowledge/concepts/architecture.md).
///
/// Não gerencia a conexão do [RelayPool] (connect/close): o pool é um
/// recurso compartilhado entre este engine e outros consumidores (ex.: o
/// chat oculto, SPEC do disfarce) — quem o constrói decide o ciclo de vida
/// da conexão.
class SyncEngine {
  SyncEngine({
    required AppDatabase database,
    required RelayPool relayPool,
    Nip44Cipher? cipher,
    EventVerifier? verifier,
  })  : _database = database,
        _relayPool = relayPool,
        _cipher = cipher ?? const RealNip44Cipher(),
        _verifier = verifier ?? const RealEventVerifier();

  final AppDatabase _database;
  final RelayPool _relayPool;
  final Nip44Cipher _cipher;
  final EventVerifier _verifier;

  /// Watermark de "último HLC publicado" (SPEC §7.2), em memória por instância
  /// de engine (uma por sessão via `syncEngineProvider`). Sem ele, cada push
  /// republicava TODAS as linhas locais — e como `push` é disparado a cada
  /// mutação (ex.: marcar uma matéria como lida), abrir cada notícia relia +
  /// serializava + cifrava o store inteiro. Com o watermark, só o delta desde
  /// o push anterior vai para a rede. `null` = primeiro push da sessão (estado
  /// completo, uma vez); não é persistido em disco, então o primeiro push após
  /// reiniciar o app republica tudo — melhoria futura, mas o caso quente
  /// (push por mutação dentro da sessão) já fica O(delta).
  Hlc? _pushWatermark;

  /// Publica os deltas locais desde o último watermark como um evento
  /// `changeset` (kind [templateChangesetKind]), cifrado com NIP-44.
  Future<void> push({
    required String secretKeyHex,
    required String publicKeyHex,
  }) async {
    // Captura o ponto atual ANTES de ler o changeset: tudo modificado até
    // aqui entra neste push, e o próximo parte daqui. Se algo mudar durante o
    // await seguinte, no pior caso é reenviado no próximo push — inofensivo
    // (merge é idempotente). HLC é monótono, então nenhuma mudança local é
    // pulada.
    final upTo = _database.crdt.canonicalTime;
    final changeset = await _database.changeset(modifiedAfter: _pushWatermark);
    // `getChangeset` devolve uma entrada por tabela (mesmo vazia): só há o que
    // publicar se alguma tabela tem linhas.
    if (changeset.values.every((rows) => rows.isEmpty)) return;

    final proto.Changeset changesetProto = changesetToProto(
      changeset,
      deviceId: _database.crdt.nodeId,
    );

    final ciphertext = await _cipher.encrypt(
      secretKeyHex: secretKeyHex,
      ownPublicKeyHex: publicKeyHex,
      plaintext: changesetProto.writeToBuffer(),
    );

    final event = nostr.Event.from(
      kind: templateChangesetKind,
      content: ciphertext,
      secretKey: secretKeyHex,
      tags: const [],
    );

    _relayPool.publish(event.toMap());
    _pushWatermark = upTo;
  }

  /// Bootstrap (SPEC §7.2): busca o último snapshot do próprio pubkey,
  /// depois os changesets desde o timestamp do snapshot, decifra, valida
  /// assinatura e aplica no store local via merge CRDT idempotente.
  Future<void> pull({
    required String secretKeyHex,
    required String publicKeyHex,
  }) async {
    const snapshotSubscription = 'bootstrap-snapshot';
    _relayPool.subscribe(snapshotSubscription, [
      {
        'kinds': [templateSnapshotKind],
        'authors': [publicKeyHex],
        '#d': [snapshotDTag],
        'limit': 1,
      },
    ]);

    final snapshotEvents = await _collectVerifiedEvents(
      subscriptionId: snapshotSubscription,
      matches: (event) =>
          event['kind'] == templateSnapshotKind &&
          event['pubkey'] == publicKeyHex,
    );

    // Watermark de corte para a busca de changesets a seguir: se há um
    // snapshot, só precisamos de changesets publicados depois dele; sem
    // snapshot (dispositivo novo, ninguém publicou ainda), busca desde o
    // início dos tempos.
    var sinceSeconds = 0;

    if (snapshotEvents.isNotEmpty) {
      final snapshotEvent = snapshotEvents.first;
      final decrypted = await _cipher.decrypt(
        secretKeyHex: secretKeyHex,
        ownPublicKeyHex: publicKeyHex,
        ciphertext: snapshotEvent['content'] as String,
      );
      final snapshot = proto.Snapshot.fromBuffer(decrypted);
      await _database.merge(snapshotToChangeset(snapshot));
      sinceSeconds = snapshot.createdAt.toInt();
    }

    const changesetSubscription = 'bootstrap-changesets';
    _relayPool.subscribe(changesetSubscription, [
      {
        'kinds': [templateChangesetKind],
        'authors': [publicKeyHex],
        'since': sinceSeconds,
      },
    ]);

    final changesetEvents = await _collectVerifiedEvents(
      subscriptionId: changesetSubscription,
      matches: (event) =>
          event['kind'] == templateChangesetKind &&
          event['pubkey'] == publicKeyHex,
    );

    for (final event in changesetEvents) {
      await _decryptAndMergeChangeset(
        event,
        secretKeyHex: secretKeyHex,
        publicKeyHex: publicKeyHex,
      );
    }
  }

  /// Mantém uma subscrição ativa para deltas em tempo real após o
  /// bootstrap (SPEC §7.2, passo 4). Cada evento verificado e decifrado é
  /// aplicado no store local; o stream emite depois de cada merge bem
  /// sucedido (útil para a UI/testes saberem que uma rodada terminou).
  Stream<void> watchRemoteChanges({
    required String secretKeyHex,
    required String publicKeyHex,
  }) {
    const liveSubscription = 'live-changesets';
    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    _relayPool.subscribe(liveSubscription, [
      {
        'kinds': [templateChangesetKind],
        'authors': [publicKeyHex],
        'since': nowSeconds,
      },
    ]);

    return _relayPool.events
        .where(
          (event) =>
              event['kind'] == templateChangesetKind &&
              event['pubkey'] == publicKeyHex,
        )
        // `verify` agora é assíncrono (Schnorr fora da UI thread): um `where`
        // síncrono não serve mais, então verifica via `asyncMap` e filtra os
        // reprovados antes de decifrar/mergear.
        .asyncMap((event) async => (event, await _verifier.verify(event)))
        .where((result) => result.$2)
        .map((result) => result.$1)
        .asyncMap((event) async {
      // Resiliência: um único changeset malformado (mas assinado) não
      // pode derrubar a stream inteira nem escapar como erro não tratado
      // (o `.listen` consumidor não tem onError) — descarta e registra,
      // segue vivo para os próximos eventos.
      try {
        await _decryptAndMergeChangeset(
          event,
          secretKeyHex: secretKeyHex,
          publicKeyHex: publicKeyHex,
        );
      } on Object catch (e, st) {
        developer.log('changeset descartado',
            name: 'sync', error: e, stackTrace: st);
      }
    });
  }

  Future<void> _decryptAndMergeChangeset(
    Map<String, Object?> event, {
    required String secretKeyHex,
    required String publicKeyHex,
  }) async {
    final decrypted = await _cipher.decrypt(
      secretKeyHex: secretKeyHex,
      ownPublicKeyHex: publicKeyHex,
      ciphertext: event['content'] as String,
    );
    final changeset = proto.Changeset.fromBuffer(decrypted);
    await _database.merge(changesetFromProto(changeset));
  }

  /// Coleta eventos de uma subscrição até o relay sinalizar `EOSE` (fim dos
  /// eventos armazenados) ou até [timeout] esgotar — o que vier primeiro.
  /// Só retorna eventos com assinatura verificada (SPEC §10.2/§10.3: relay
  /// não é confiável, nenhum evento entra no store sem verificação prévia).
  /// Sempre fecha a subscrição antes de retornar.
  Future<List<Map<String, Object?>>> _collectVerifiedEvents({
    required String subscriptionId,
    required bool Function(Map<String, Object?> event) matches,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    // Bufferiza os eventos crus de forma síncrona; a verificação (Schnorr
    // fora da UI thread, agora assíncrona) só roda DEPOIS do EOSE. Verificar
    // dentro do stream correria com o EOSE: como cada verificação tem um hop
    // de isolate, o `done.complete()` do EOSE poderia disparar antes de um
    // evento recebido logo antes do EOSE terminar de ser verificado — e ele
    // seria perdido do bootstrap.
    final rawCollected = <Map<String, Object?>>[];
    final done = Completer<void>();

    final eventsSubscription =
        _relayPool.events.where(matches).listen(rawCollected.add);
    final eoseSubscription =
        _relayPool.eoseNotices.where((id) => id == subscriptionId).listen((_) {
      if (!done.isCompleted) done.complete();
    });

    await done.future.timeout(timeout, onTimeout: () {});

    await eventsSubscription.cancel();
    await eoseSubscription.cancel();
    _relayPool.unsubscribe(subscriptionId);

    final verified = <Map<String, Object?>>[];
    for (final event in rawCollected) {
      if (await _verifier.verify(event)) verified.add(event);
    }
    return verified;
  }
}

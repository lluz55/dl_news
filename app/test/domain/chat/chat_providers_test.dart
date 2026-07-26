import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nostr/nostr.dart' as nostr;
import 'package:dl_news/data/local/hidden/hidden_database.dart';
import 'package:dl_news/domain/chat/chat_message.dart';
import 'package:dl_news/domain/chat/chat_providers.dart';

void main() {
  late Directory tempDir;
  late HiddenDatabase database;
  late ProviderContainer rootContainer;
  late ProviderContainer scopedContainer;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('chat_providers_test');
    database = await HiddenDatabase.setup(
      cipherKey: List.filled(32, 1),
      path: '${tempDir.path}/db.sqlite',
    );

    // Um `ProviderContainer` filho com `parent:` reproduz exatamente a
    // mesma relação que dois `ProviderScope` aninhados no widget tree —
    // `main.dart` só sobrescreve `hiddenDatabaseProvider`/
    // `ownNostrKeysProvider` no escopo aninhado que cria ao desbloquear o
    // baú; o escopo raiz (aqui, `rootContainer`) fica com os dois no
    // estado padrão (que lança se lido diretamente).
    rootContainer = ProviderContainer();
    scopedContainer = ProviderContainer(
      parent: rootContainer,
      overrides: [
        hiddenDatabaseProvider.overrideWithValue(database),
        ownNostrKeysProvider.overrideWithValue(nostr.Keys.generate()),
      ],
    );
  });

  tearDown(() async {
    scopedContainer.dispose();
    rootContainer.dispose();
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  /// Regressão: sem `chatRepositoryProvider` (e tudo que depende dele)
  /// declarar `dependencies: [hiddenDatabaseProvider, ownNostrKeysProvider]`,
  /// o Riverpod lança em runtime ao ler qualquer um deles do container
  /// filho ("Tried to read ... from a place where one of its dependencies
  /// were overridden but the provider is not") — foi exatamente o que
  /// aconteceu ao abrir `ConversationsScreen` de verdade pela primeira vez.
  test(
      'chatContactsProvider/chatThreadsProvider não lançam quando lidos do '
      'container filho que só sobrescreve '
      'hiddenDatabaseProvider/ownNostrKeysProvider', () async {
    expect(() => scopedContainer.read(chatContactsProvider), returnsNormally);
    expect(() => scopedContainer.read(chatThreadsProvider), returnsNormally);

    // Drena as subscrições dos `watch()` disparados pelos reads acima antes
    // do `tearDown` fechar o banco — sem isto, a consulta assíncrona do
    // `sqlite_crdt` às vezes só chega depois do teste "terminar" e quebra
    // em cima do banco já fechado (isolate do `sqflite_common_ffi`).
    await scopedContainer.read(chatContactsProvider.future);
    await scopedContainer.read(chatThreadsProvider.future);
  });

  test(
      'chatThreadsProvider ordena por atividade recente, não só criação da '
      'thread', () async {
    final repository = scopedContainer.read(chatRepositoryProvider);
    final olderPeer = nostr.Keys.generate().public;
    final newerPeer = nostr.Keys.generate().public;

    // `olderPeer` cria a thread primeiro, mas recebe a mensagem mais nova
    // depois — deve aparecer antes de `newerPeer` (thread mais nova, sem
    // mensagem), já que a ordenação é por última atividade.
    final olderThreadId = await repository.ensureThreadWith(olderPeer);
    await repository.ensureThreadWith(newerPeer);
    await repository.saveMessage(
      ChatMessage(
        id: 'm1',
        threadId: olderThreadId,
        senderPubkey: olderPeer,
        body: 'oi',
        sentAt: DateTime.now(),
      ),
    );

    final threads = await scopedContainer.read(chatThreadsProvider.future);
    expect(threads.first.id, olderThreadId);
  });
}

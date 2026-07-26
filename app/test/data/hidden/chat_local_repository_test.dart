import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dl_news/data/local/hidden/chat_local_repository.dart';
import 'package:dl_news/data/local/hidden/hidden_database.dart';
import 'package:dl_news/domain/chat/chat_message.dart';
import 'package:dl_news/domain/chat/chat_thread.dart';

void main() {
  late Directory tempDir;
  late HiddenDatabase database;
  late ChatLocalRepository repository;

  const ownPubkey = 'own-pubkey';
  const peerPubkey = 'peer-pubkey';

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('chat_local_repository_test');
    database = await HiddenDatabase.setup(
      cipherKey: [1, 2, 3, 4],
      path: '${tempDir.path}/db.sqlite',
    );
    repository = ChatLocalRepository(database, ownPubkey: ownPubkey);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  test('addContact + watchContacts', () async {
    await repository.addContact(pubkey: peerPubkey, alias: 'Amigo');

    final contacts = await repository.watchContacts().first;
    expect(contacts, hasLength(1));
    expect(contacts.single.pubkey, peerPubkey);
    expect(contacts.single.alias, 'Amigo');
  });

  test('addContact duas vezes com a mesma pubkey atualiza o alias', () async {
    await repository.addContact(pubkey: peerPubkey, alias: 'Antigo');
    await repository.addContact(pubkey: peerPubkey, alias: 'Novo');

    final contacts = await repository.watchContacts().first;
    expect(contacts, hasLength(1));
    expect(contacts.single.alias, 'Novo');
  });

  test('ensureThreadWith é idempotente e determinístico', () async {
    final id1 = await repository.ensureThreadWith(peerPubkey);
    final id2 = await repository.ensureThreadWith(peerPubkey);

    expect(id1, id2);
    expect(id1, ChatThread.idFor([ownPubkey, peerPubkey]));

    final threads = await repository.watchThreads().first;
    expect(threads, hasLength(1));
  });

  test('saveMessage + watchMessages, ordenadas por sentAt', () async {
    final threadId = await repository.ensureThreadWith(peerPubkey);

    await repository.saveMessage(
      ChatMessage(
        id: 'm2',
        threadId: threadId,
        senderPubkey: peerPubkey,
        body: 'segunda',
        sentAt: DateTime.fromMillisecondsSinceEpoch(2000),
      ),
    );
    await repository.saveMessage(
      ChatMessage(
        id: 'm1',
        threadId: threadId,
        senderPubkey: ownPubkey,
        body: 'primeira',
        sentAt: DateTime.fromMillisecondsSinceEpoch(1000),
      ),
    );

    final messages = await repository.watchMessages(threadId).first;
    expect(messages.map((m) => m.body), ['primeira', 'segunda']);
  });

  test('saveMessage com o mesmo id duas vezes não duplica', () async {
    final threadId = await repository.ensureThreadWith(peerPubkey);
    final message = ChatMessage(
      id: 'm1',
      threadId: threadId,
      senderPubkey: peerPubkey,
      body: 'oi',
      sentAt: DateTime.now(),
    );

    await repository.saveMessage(message);
    await repository.saveMessage(message);

    final messages = await repository.watchMessages(threadId).first;
    expect(messages, hasLength(1));
  });
}

import '../../../domain/chat/chat_contact.dart';
import '../../../domain/chat/chat_message.dart';
import '../../../domain/chat/chat_repository.dart';
import '../../../domain/chat/chat_thread.dart';
import 'hidden_database.dart';

/// Implementação do [ChatRepository] sobre o [HiddenDatabase] (Fase D) —
/// mesmo tratamento das demais implementações locais deste template: única
/// camada que sabe falar SQL para o chat oculto.
class ChatLocalRepository implements ChatRepository {
  ChatLocalRepository(this._db, {required this.ownPubkey});

  final HiddenDatabase _db;
  final String ownPubkey;

  @override
  Stream<List<ChatContact>> watchContacts() {
    return _db.crdt
        .watch(
          'SELECT * FROM chat_contacts WHERE is_deleted = 0 ORDER BY alias',
        )
        .map((rows) => rows.map(ChatContact.fromRow).toList(growable: false));
  }

  @override
  Future<void> addContact({required String pubkey, required String alias}) {
    return _db.crdt.execute(
      '''
      INSERT INTO chat_contacts (pubkey, alias) VALUES (?1, ?2)
      ON CONFLICT(pubkey) DO UPDATE SET alias = excluded.alias
      ''',
      [pubkey, alias],
    );
  }

  /// Ordenado por atividade recente (mensagem mais nova, ou criação da
  /// thread se ainda não tem nenhuma) — não só `created_at`, senão uma
  /// conversa ativa mas antiga nunca subiria na lista (`ConversationsScreen`
  /// mostra todas as threads juntas, tipo WhatsApp/Telegram, então a ordem
  /// importa).
  @override
  Stream<List<ChatThread>> watchThreads() {
    return _db.crdt.watch(
      '''
      SELECT * FROM chat_threads t WHERE is_deleted = 0
      ORDER BY COALESCE(
        (SELECT MAX(sent_at) FROM chat_messages m
          WHERE m.thread_id = t.id AND m.is_deleted = 0),
        t.created_at
      ) DESC
      ''',
    ).map((rows) => rows.map(ChatThread.fromRow).toList(growable: false));
  }

  @override
  Future<String> ensureThreadWith(String peerPubkey) async {
    final participants = [ownPubkey, peerPubkey];
    final threadId = ChatThread.idFor(participants);

    final existing = await _db.crdt.query(
      'SELECT id FROM chat_threads WHERE id = ?1 AND is_deleted = 0',
      [threadId],
    );
    if (existing.isNotEmpty) return threadId;

    await _db.crdt.execute(
      '''
      INSERT INTO chat_threads (id, participant_pubkeys_json, created_at)
        VALUES (?1, ?2, ?3)
      ON CONFLICT(id) DO NOTHING
      ''',
      [
        threadId,
        (List<String>.from(participants)..sort()).join(','),
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
    return threadId;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String threadId) {
    return _db.crdt
        .watch(
          'SELECT * FROM chat_messages WHERE thread_id = ?1 AND is_deleted = 0 ORDER BY sent_at',
          () => [threadId],
        )
        .map((rows) => rows.map(ChatMessage.fromRow).toList(growable: false));
  }

  @override
  Future<void> saveMessage(ChatMessage message) {
    return _db.crdt.execute(
      '''
      INSERT INTO chat_messages (id, thread_id, sender_pubkey, body, sent_at)
        VALUES (?1, ?2, ?3, ?4, ?5)
      ON CONFLICT(id) DO NOTHING
      ''',
      [
        message.id,
        message.threadId,
        message.senderPubkey,
        message.body,
        message.sentAt.millisecondsSinceEpoch,
      ],
    );
  }
}

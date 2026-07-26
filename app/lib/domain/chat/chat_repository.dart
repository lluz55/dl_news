import 'chat_contact.dart';
import 'chat_message.dart';
import 'chat_thread.dart';

/// Porta do domínio do chat oculto (SPEC do disfarce, Fase E). A
/// implementação concreta (`ChatLocalRepository`) fala com o
/// `HiddenDatabase` (Fase D) — nunca com a rede diretamente; quem publica/
/// recebe eventos Nostr é o `ChatSyncEngine`, que usa esta mesma porta
/// para persistir o que chega e ler o que precisa publicar.
abstract class ChatRepository {
  Stream<List<ChatContact>> watchContacts();

  Future<void> addContact({required String pubkey, required String alias});

  Stream<List<ChatThread>> watchThreads();

  /// Retorna o id da thread com [peerPubkey], criando-a se ainda não
  /// existir. Determinístico (`ChatThread.idFor`) — chamar duas vezes com
  /// o mesmo par nunca duplica a thread.
  Future<String> ensureThreadWith(String peerPubkey);

  Stream<List<ChatMessage>> watchMessages(String threadId);

  Future<void> saveMessage(ChatMessage message);
}

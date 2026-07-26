class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.threadId,
    required this.senderPubkey,
    required this.body,
    required this.sentAt,
  });

  final String id;
  final String threadId;
  final String senderPubkey;
  final String body;
  final DateTime sentAt;

  ChatMessage copyWith({String? threadId}) => ChatMessage(
        id: id,
        threadId: threadId ?? this.threadId,
        senderPubkey: senderPubkey,
        body: body,
        sentAt: sentAt,
      );

  factory ChatMessage.fromRow(Map<String, Object?> row) => ChatMessage(
        id: row['id'] as String,
        threadId: row['thread_id'] as String,
        senderPubkey: row['sender_pubkey'] as String,
        body: row['body'] as String,
        sentAt: DateTime.fromMillisecondsSinceEpoch(row['sent_at'] as int),
      );
}

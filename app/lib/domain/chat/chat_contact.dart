class ChatContact {
  const ChatContact({required this.pubkey, required this.alias});

  final String pubkey;
  final String alias;

  factory ChatContact.fromRow(Map<String, Object?> row) => ChatContact(
        pubkey: row['pubkey'] as String,
        alias: row['alias'] as String,
      );
}

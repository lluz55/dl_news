/// `participantPubkeys` (não um único campo `peerPubkey`) de propósito:
/// hoje sempre tem 2 entradas (o próprio usuário + o par), mas isso deixa
/// o esquema pronto para grupos (fora de escopo agora) sem exigir uma
/// migração destrutiva depois.
class ChatThread {
  const ChatThread({
    required this.id,
    required this.participantPubkeys,
    required this.createdAt,
  });

  final String id;
  final List<String> participantPubkeys;
  final DateTime createdAt;

  factory ChatThread.fromRow(Map<String, Object?> row) => ChatThread(
        id: row['id'] as String,
        participantPubkeys:
            (row['participant_pubkeys_json'] as String).split(','),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      );

  /// Id determinístico a partir do par de participantes — as duas pontas
  /// da conversa chegam ao mesmo id de thread independentemente, sem
  /// precisar de coordenação (basta ordenar as pubkeys).
  static String idFor(List<String> pubkeys) =>
      (List<String>.from(pubkeys)..sort()).join(':');
}

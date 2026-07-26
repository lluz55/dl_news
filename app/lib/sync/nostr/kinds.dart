/// Constantes de protocolo compartilhadas com a CLI Go
/// (`cli/internal/protocol/kinds.go`) — fonte normativa em
/// `shared/PROTOCOL.md`. Mudar qualquer valor aqui é uma mudança de
/// protocolo: precisa ser coordenada nos dois lados e registrada lá.
const int templateSnapshotKind = 30078; // NIP-78, addressable
const int templateChangesetKind = 9411; // TEMPLATE_CHANGESET_KIND
const String snapshotDTag = 'dl-news-snapshot';
const int currentSchemaVersion = 1;

/// Kinds do NIP-17/NIP-59 (chat oculto, SPEC do disfarce Fase E) — padrão
/// do protocolo Nostr, não constantes do template como as acima; espelham
/// `nostr.DirectMessage.kindDirectMessage`/`nostr.GiftWrap.kindSeal`/
/// `kindGiftWrap` de `package:nostr`. O disfarce e o chat oculto
/// compartilham o mesmo [RelayPool] (mesma conexão WebSocket) — só o
/// `kind` do evento os diferencia no fio.
const int nip17RumorKind = 14;
const int nip17SealKind = 13;
const int nip17GiftWrapKind = 1059;

/// Kinds de comunicação dev→usuário (SPEC §7.4). Payload JSON cifrado NIP-44
/// entre o pubkey do desenvolvedor e o pubkey do usuário (shared/PROTOCOL.md §7).
/// Faixa 5000–5003 reservada no protocolo do template.
const int devPingKind = 5001;
const int devPongKind = 5002;
const int devUpdateKind = 5003;

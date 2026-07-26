// Package protocol contém as constantes normativas do protocolo de sync
// (shared/PROTOCOL.md) — espelha app/lib/sync/nostr/kinds.dart. Mudar
// qualquer valor aqui é uma mudança de protocolo coordenada nos dois lados.
package protocol

const (
	TemplateSnapshotKind  = 30078 // NIP-78, addressable
	TemplateChangesetKind = 9411  // TEMPLATE_CHANGESET_KIND
	SnapshotDTag          = "dl-news-snapshot"
	CurrentSchemaVersion  = 1

	DevPingKind   = 5001 // dev→user: ping (espera pong)
	DevPongKind   = 5002 // user→dev: pong (resposta ao ping)
	DevUpdateKind = 5003 // dev→user: notificação de atualização

	Nip17RumorKind    = 14
	Nip17SealKind     = 13
	Nip17GiftWrapKind = 1059
)

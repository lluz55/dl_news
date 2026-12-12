package cmd

import (
	"context"
	"flag"
	"fmt"
	"time"

	gonostr "github.com/nbd-wtf/go-nostr"

	"dl_news/cli/internal/protocol"
	"dl_news/cli/internal/protocol/syncv1"
)

// import lê um Snapshot em protojson, cifra com NIP-44 e publica como o
// evento endereçável de snapshot (NIP-78, tag d fixa). Substitui o
// snapshot atual no relay — por isso exige --yes.
func runImport(args []string) error {
	fs := flag.NewFlagSet("import", flag.ExitOnError)
	file := fs.String("file", "", "arquivo protojson com o Snapshot (obrigatório)")
	relays := fs.String("relays", defaultRelays, "relays separados por vírgula")
	keyPath := fs.String("key", "", "arquivo da chave secreta; default: caminho padrão da keystore")
	yes := fs.Bool("yes", false, "confirma a substituição do snapshot remoto")
	timeout := fs.Duration("timeout", 10*time.Second, "tempo máximo de publicação")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if *file == "" {
		return fmt.Errorf("--file é obrigatório")
	}
	snap := &syncv1.Snapshot{}
	if err := readProtoJSON(*file, snap); err != nil {
		return err
	}
	if !*yes {
		return fmt.Errorf("import substitui o snapshot remoto (%d linha(s)); repita com --yes", len(snap.Rows))
	}
	if snap.SchemaVersion == 0 {
		snap.SchemaVersion = protocol.CurrentSchemaVersion
	}
	if snap.DeviceId == "" {
		snap.DeviceId = "cli"
	}
	if snap.CreatedAt == 0 {
		snap.CreatedAt = nowUnix()
	}
	sk, err := loadKey(*keyPath)
	if err != nil {
		return err
	}

	ctx, cancel := context.WithTimeout(context.Background(), *timeout)
	defer cancel()
	tags := gonostr.Tags{{"d", protocol.SnapshotDTag}}
	id, err := publishSealed(ctx, splitRelays(*relays), sk, protocol.TemplateSnapshotKind, tags, snap)
	if err != nil {
		return err
	}
	fmt.Printf("import: snapshot com %d linha(s) publicado (evento %s)\n", len(snap.Rows), id)
	return nil
}

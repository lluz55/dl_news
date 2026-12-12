package cmd

import (
	"context"
	"flag"
	"fmt"
	"time"

	"dl_news/cli/internal/protocol"
	"dl_news/cli/internal/protocol/syncv1"
)

// push lê um Changeset em protojson (shared/proto/changeset.proto), cifra
// com NIP-44 (auto-cifra) e publica como kind TemplateChangesetKind.
func runPush(args []string) error {
	fs := flag.NewFlagSet("push", flag.ExitOnError)
	file := fs.String("file", "", "arquivo protojson com o Changeset (obrigatório)")
	relays := fs.String("relays", defaultRelays, "relays separados por vírgula")
	keyPath := fs.String("key", "", "arquivo da chave secreta; default: caminho padrão da keystore")
	timeout := fs.Duration("timeout", 10*time.Second, "tempo máximo de publicação")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if *file == "" {
		return fmt.Errorf("--file é obrigatório")
	}
	cs := &syncv1.Changeset{}
	if err := readProtoJSON(*file, cs); err != nil {
		return err
	}
	if len(cs.Changes) == 0 {
		return fmt.Errorf("changeset sem alterações em %s", *file)
	}
	if cs.SchemaVersion == 0 {
		cs.SchemaVersion = protocol.CurrentSchemaVersion
	}
	if cs.DeviceId == "" {
		cs.DeviceId = "cli"
	}
	if cs.CreatedAt == 0 {
		cs.CreatedAt = nowUnix()
	}
	sk, err := loadKey(*keyPath)
	if err != nil {
		return err
	}

	ctx, cancel := context.WithTimeout(context.Background(), *timeout)
	defer cancel()
	id, err := publishSealed(ctx, splitRelays(*relays), sk, protocol.TemplateChangesetKind, nil, cs)
	if err != nil {
		return err
	}
	fmt.Printf("push: changeset com %d alteração(ões) publicado (evento %s)\n", len(cs.Changes), id)
	return nil
}

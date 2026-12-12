package cmd

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"time"

	"google.golang.org/protobuf/encoding/protojson"
)

// export decifra o estado remoto (snapshot + changesets) e grava em JSON.
// O arquivo contém dados em texto plano: é gravado com permissão 0600.
func runExport(args []string) error {
	fs := flag.NewFlagSet("export", flag.ExitOnError)
	out := fs.String("out", "export.json", "arquivo de saída")
	relays := fs.String("relays", defaultRelays, "relays separados por vírgula")
	keyPath := fs.String("key", "", "arquivo da chave secreta; default: caminho padrão da keystore")
	timeout := fs.Duration("timeout", 10*time.Second, "tempo máximo de coleta")
	if err := fs.Parse(args); err != nil {
		return err
	}
	sk, err := loadKey(*keyPath)
	if err != nil {
		return err
	}

	ctx, cancel := context.WithTimeout(context.Background(), *timeout)
	defer cancel()
	st, err := fetchSyncState(ctx, splitRelays(*relays), sk)
	if err != nil {
		return err
	}

	m := protojson.MarshalOptions{UseProtoNames: true}
	doc := struct {
		Snapshot   json.RawMessage   `json:"snapshot,omitempty"`
		Changesets []json.RawMessage `json:"changesets"`
	}{Changesets: []json.RawMessage{}}
	if st.Snapshot != nil {
		if doc.Snapshot, err = m.Marshal(st.Snapshot); err != nil {
			return err
		}
	}
	for _, cs := range st.Changesets {
		b, err := m.Marshal(cs)
		if err != nil {
			return err
		}
		doc.Changesets = append(doc.Changesets, b)
	}
	data, err := json.MarshalIndent(doc, "", "  ")
	if err != nil {
		return err
	}
	if err := os.WriteFile(*out, data, 0o600); err != nil {
		return err
	}
	fmt.Printf("export: snapshot=%t, %d changeset(s) decifrados em %s (descartados: %d)\n",
		st.Snapshot != nil, len(st.Changesets), *out, st.Skipped)
	return nil
}

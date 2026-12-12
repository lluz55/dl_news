package cmd

import (
	"context"
	"flag"
	"fmt"
	"time"
)

// pull busca o snapshot mais recente e os changesets do usuário, verifica
// assinaturas, decifra (NIP-44) e decodifica (protobuf), e mostra um
// resumo. Para o conteúdo completo em JSON use 'export'.
func runPull(args []string) error {
	fs := flag.NewFlagSet("pull", flag.ExitOnError)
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

	if st.Snapshot != nil {
		fmt.Printf("snapshot: schema v%d, %d linha(s), dispositivo %s\n",
			st.Snapshot.SchemaVersion, len(st.Snapshot.Rows), st.Snapshot.DeviceId)
	} else {
		fmt.Println("snapshot: nenhum")
	}
	changes := 0
	for _, cs := range st.Changesets {
		changes += len(cs.Changes)
	}
	fmt.Printf("changesets: %d (%d alteração(ões) de campo)\n", len(st.Changesets), changes)
	if st.Skipped > 0 {
		fmt.Printf("descartados: %d evento(s) com assinatura, autor ou cifra inválidos\n", st.Skipped)
	}
	return nil
}

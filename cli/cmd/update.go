package cmd

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"time"

	gonostr "github.com/nbd-wtf/go-nostr"
	"github.com/nbd-wtf/go-nostr/nip44"

	internalnostr "dl_news/cli/internal/nostr"
	"dl_news/cli/internal/protocol"
)

// update publica uma notificação de atualização para um ou mais usuários.
// Se nenhum --pubkey for informado, a mensagem é impressa em stdout em vez
// de publicada (dry-run). Aceita múltiplos --pubkey para broadcast.
func runUpdate(args []string) error {
	fs := flag.NewFlagSet("update", flag.ExitOnError)
	pubkeys := fs.String("pubkey", "", "pubkey(s) do(s) usuário(s) (hex, separados por vírgula)")
	message := fs.String("message", "", "mensagem da notificação (obrigatório)")
	relays := fs.String("relays", "wss://relay.damus.io,wss://nos.lol,wss://relay.nostr.band,wss://offchain.pub,wss://relay.snort.social", "relays separados por vírgula")
	keyPath := fs.String("key", "", "arquivo da chave secreta; default: caminho padrão da keystore")
	if err := fs.Parse(args); err != nil {
		return err
	}

	if *message == "" {
		return fmt.Errorf("--message é obrigatório")
	}

	if *pubkeys == "" {
		fmt.Printf("[dry-run] mensagem: %s\n", *message)
		fmt.Println("nenhum --pubkey informado — mensagem não publicada")
		return nil
	}

	sk, err := loadKey(*keyPath)
	if err != nil {
		return err
	}

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	client, err := internalnostr.Connect(ctx, splitRelays(*relays))
	if err != nil {
		return err
	}
	defer client.Close()

	payload := map[string]any{
		"type":    "update",
		"id":      fmt.Sprintf("update_%d", time.Now().UnixNano()),
		"ts":      time.Now().Unix(),
		"message": *message,
	}
	payloadJSON, err := json.Marshal(payload)
	if err != nil {
		return fmt.Errorf("serializar payload: %w", err)
	}

	for _, pk := range splitRelays(*pubkeys) {
		convKey, err := nip44.GenerateConversationKey(pk, sk)
		if err != nil {
			fmt.Printf("erro ao derivar chave de conversa para %s: %v\n", pk, err)
			continue
		}
		ciphertext, err := nip44.Encrypt(string(payloadJSON), convKey)
		if err != nil {
			fmt.Printf("erro ao cifrar para %s: %v\n", pk, err)
			continue
		}

		ev := gonostr.Event{
			CreatedAt: gonostr.Now(),
			Kind:      protocol.DevUpdateKind,
			Tags: gonostr.Tags{
				{"p", pk},
			},
			Content: ciphertext,
		}
		if err := ev.Sign(sk); err != nil {
			fmt.Printf("erro ao assinar evento para %s: %v\n", pk, err)
			continue
		}

		if err := client.Publish(ctx, ev); err != nil {
			fmt.Printf("erro ao publicar para %s: %v\n", pk, err)
			continue
		}
		fmt.Printf("notificação enviada para %s\n", pk)
	}

	return nil
}

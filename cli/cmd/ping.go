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

// ping envia um ping NIP-44 cifrado para um pubkey de usuário e aguarda
// resposta (pong). Exit 0 se online, exit 1 se timeout.
func runPing(args []string) error {
	fs := flag.NewFlagSet("ping", flag.ExitOnError)
	pubkey := fs.String("pubkey", "", "pubkey do usuário (hex) — obrigatório")
	relays := fs.String("relays", "wss://relay.damus.io,wss://nos.lol,wss://relay.nostr.band,wss://offchain.pub,wss://relay.snort.social", "relays separados por vírgula")
	keyPath := fs.String("key", "", "arquivo da chave secreta; default: caminho padrão da keystore")
	timeout := fs.Duration("timeout", 30*time.Second, "tempo máximo de espera pelo pong")
	if err := fs.Parse(args); err != nil {
		return err
	}

	if *pubkey == "" {
		return fmt.Errorf("--pubkey é obrigatório")
	}

	sk, err := loadKey(*keyPath)
	if err != nil {
		return err
	}

	devPubkey, err := gonostr.GetPublicKey(sk)
	if err != nil {
		return err
	}

	ctx, cancel := context.WithTimeout(context.Background(), *timeout)
	defer cancel()

	client, err := internalnostr.Connect(ctx, splitRelays(*relays))
	if err != nil {
		return err
	}
	defer client.Close()

	// Gera ID único para o ping.
	pingID := fmt.Sprintf("ping_%d", time.Now().UnixNano())

	// Payload do ping.
	payload := map[string]any{
		"type": "ping",
		"id":   pingID,
		"ts":   time.Now().Unix(),
	}
	payloadJSON, err := json.Marshal(payload)
	if err != nil {
		return fmt.Errorf("serializar payload: %w", err)
	}

	// Cifra com NIP-44 para o usuário.
	convKey, err := nip44.GenerateConversationKey(*pubkey, sk)
	if err != nil {
		return fmt.Errorf("derivar chave de conversa: %w", err)
	}
	ciphertext, err := nip44.Encrypt(string(payloadJSON), convKey)
	if err != nil {
		return fmt.Errorf("cifrar payload: %w", err)
	}

	// Cria e assina o evento.
	ev := gonostr.Event{
		CreatedAt: gonostr.Now(),
		Kind:      protocol.DevPingKind,
		Tags: gonostr.Tags{
			{"p", *pubkey},
		},
		Content: ciphertext,
	}
	if err := ev.Sign(sk); err != nil {
		return fmt.Errorf("assinar evento: %w", err)
	}

	// Publica o ping.
	if err := client.Publish(ctx, ev); err != nil {
		return fmt.Errorf("publicar ping: %w", err)
	}
	fmt.Printf("ping enviado para %s, aguardando pong…\n", *pubkey)

	// Escuta pong (kind 5002, #p = devPubkey).
	pongCtx, pongCancel := context.WithTimeout(ctx, *timeout)
	defer pongCancel()

	pongChan := make(chan map[string]any, 1)
	go func() {
		events, err := client.FetchEvents(pongCtx, gonostr.Filters{
			gonostr.Filter{
				Kinds:   []int{protocol.DevPongKind},
				Authors: []string{*pubkey},
				Tags:    gonostr.TagMap{"p": []string{devPubkey}},
			},
		})
		if err != nil || len(events) == 0 {
			return
		}
		// Tenta decifrar cada evento recebido.
		for _, e := range events {
			pongConvKey, err := nip44.GenerateConversationKey(*pubkey, sk)
			if err != nil {
				continue
			}
			decrypted, err := nip44.Decrypt(e.Content, pongConvKey)
			if err != nil {
				continue
			}
			var pong map[string]any
			if err := json.Unmarshal([]byte(decrypted), &pong); err != nil {
				continue
			}
			if pong["id"] == pingID {
				pongChan <- pong
				return
			}
		}
	}()

	select {
	case pong := <-pongChan:
		device, _ := pong["device"].(string)
		version, _ := pong["appVersion"].(string)
		fmt.Printf("USUÁRIO ONLINE — dispositivo: %s, versão: %s\n", device, version)
		return nil
	case <-ctx.Done():
		fmt.Println("USUÁRIO OFFLINE — nenhum pong recebido dentro do timeout")
		return fmt.Errorf("timeout")
	}
}

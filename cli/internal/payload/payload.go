// Package payload implementa o envelope do protocolo de sync
// (shared/PROTOCOL.md §2): protobuf → base64 → NIP-44 v2 com auto-cifra
// (par = a própria pubkey). Espelha app/lib/sync/nip44_cipher.dart: o
// NIP-44 opera sobre string UTF-8, então os bytes protobuf passam por
// base64 antes de cifrar — os dois lados precisam concordar nisso.
package payload

import (
	"encoding/base64"
	"fmt"

	gonostr "github.com/nbd-wtf/go-nostr"
	"github.com/nbd-wtf/go-nostr/nip44"
	"google.golang.org/protobuf/proto"
)

// Seal serializa msg e cifra para a própria identidade de sk.
func Seal(sk string, msg proto.Message) (string, error) {
	key, err := selfKey(sk)
	if err != nil {
		return "", err
	}
	raw, err := proto.Marshal(msg)
	if err != nil {
		return "", fmt.Errorf("serializar protobuf: %w", err)
	}
	return nip44.Encrypt(base64.StdEncoding.EncodeToString(raw), key)
}

// Open decifra content (auto-cifra de sk) e decodifica em msg.
func Open(sk, content string, msg proto.Message) error {
	key, err := selfKey(sk)
	if err != nil {
		return err
	}
	plain, err := nip44.Decrypt(content, key)
	if err != nil {
		return fmt.Errorf("decifrar NIP-44: %w", err)
	}
	raw, err := base64.StdEncoding.DecodeString(plain)
	if err != nil {
		return fmt.Errorf("base64 do payload: %w", err)
	}
	if err := proto.Unmarshal(raw, msg); err != nil {
		return fmt.Errorf("decodificar protobuf: %w", err)
	}
	return nil
}

func selfKey(sk string) ([32]byte, error) {
	pk, err := gonostr.GetPublicKey(sk)
	if err != nil {
		return [32]byte{}, err
	}
	return nip44.GenerateConversationKey(pk, sk)
}

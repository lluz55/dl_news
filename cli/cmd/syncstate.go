package cmd

import (
	"context"
	"fmt"
	"os"
	"sort"
	"time"

	gonostr "github.com/nbd-wtf/go-nostr"
	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"

	internalnostr "dl_news/cli/internal/nostr"
	"dl_news/cli/internal/payload"
	"dl_news/cli/internal/protocol"
	"dl_news/cli/internal/protocol/syncv1"
)

const defaultRelays = "wss://relay.damus.io,wss://nos.lol,wss://relay.nostr.band,wss://offchain.pub,wss://relay.snort.social"

// syncState é o estado remoto decifrado: o snapshot mais recente (se
// houver) e os changesets, em ordem de created_at do evento.
type syncState struct {
	Snapshot   *syncv1.Snapshot
	Changesets []*syncv1.Changeset
	Skipped    int // eventos descartados (assinatura/autor/decifra inválidos)
}

// fetchSyncState busca e decifra o estado do usuário de sk. Relays não são
// confiáveis (SPEC §10.3): todo evento tem assinatura e autor verificados
// antes de decifrar; os que falham são contados em Skipped, não abortam.
func fetchSyncState(ctx context.Context, relays []string, sk string) (*syncState, error) {
	pk, err := gonostr.GetPublicKey(sk)
	if err != nil {
		return nil, err
	}
	client, err := internalnostr.Connect(ctx, relays)
	if err != nil {
		return nil, err
	}
	defer client.Close()

	events, err := client.FetchEvents(ctx, gonostr.Filters{
		{Kinds: []int{protocol.TemplateSnapshotKind}, Authors: []string{pk},
			Tags: gonostr.TagMap{"d": []string{protocol.SnapshotDTag}}},
		{Kinds: []int{protocol.TemplateChangesetKind}, Authors: []string{pk}},
	})
	if err != nil {
		return nil, err
	}
	sort.Slice(events, func(i, j int) bool { return events[i].CreatedAt < events[j].CreatedAt })

	st := &syncState{}
	var snapAt gonostr.Timestamp
	for _, ev := range events {
		if ev.PubKey != pk {
			st.Skipped++
			continue
		}
		if ok, err := ev.CheckSignature(); err != nil || !ok {
			st.Skipped++
			continue
		}
		switch ev.Kind {
		case protocol.TemplateSnapshotKind:
			snap := &syncv1.Snapshot{}
			if payload.Open(sk, ev.Content, snap) != nil {
				st.Skipped++
				continue
			}
			if st.Snapshot == nil || ev.CreatedAt >= snapAt {
				st.Snapshot, snapAt = snap, ev.CreatedAt
			}
		case protocol.TemplateChangesetKind:
			cs := &syncv1.Changeset{}
			if payload.Open(sk, ev.Content, cs) != nil {
				st.Skipped++
				continue
			}
			st.Changesets = append(st.Changesets, cs)
		}
	}
	return st, nil
}

// publishSealed cifra msg, assina um evento do kind dado e publica.
func publishSealed(ctx context.Context, relays []string, sk string, kind int, tags gonostr.Tags, msg proto.Message) (string, error) {
	content, err := payload.Seal(sk, msg)
	if err != nil {
		return "", err
	}
	ev := gonostr.Event{
		Kind:      kind,
		CreatedAt: gonostr.Now(),
		Tags:      tags,
		Content:   content,
	}
	if err := ev.Sign(sk); err != nil {
		return "", err
	}
	client, err := internalnostr.Connect(ctx, relays)
	if err != nil {
		return "", err
	}
	defer client.Close()
	if err := client.Publish(ctx, ev); err != nil {
		return "", err
	}
	return ev.ID, nil
}

// readProtoJSON lê um arquivo protojson (nomes de campo do .proto ou
// lowerCamel) em msg.
func readProtoJSON(path string, msg proto.Message) error {
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	if err := protojson.Unmarshal(data, msg); err != nil {
		return fmt.Errorf("ler %s como %T: %w", path, msg, err)
	}
	return nil
}

func nowUnix() int64 { return time.Now().Unix() }

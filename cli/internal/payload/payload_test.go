package payload

import (
	"testing"

	gonostr "github.com/nbd-wtf/go-nostr"
	"google.golang.org/protobuf/proto"

	"dl_news/cli/internal/protocol/syncv1"
)

func TestSealOpenRoundTrip(t *testing.T) {
	sk := gonostr.GeneratePrivateKey()
	in := &syncv1.Changeset{
		SchemaVersion: 1,
		DeviceId:      "dev-a",
		Changes: []*syncv1.FieldChange{{
			Table: "story_user_state", RowId: "42", FieldName: "read", ValueJson: "1",
			Hlc: &syncv1.HybridLogicalClock{PhysicalMs: 1700000000000, Logical: 3, NodeId: "n1"},
		}},
	}
	content, err := Seal(sk, in)
	if err != nil {
		t.Fatal(err)
	}
	out := &syncv1.Changeset{}
	if err := Open(sk, content, out); err != nil {
		t.Fatal(err)
	}
	if !proto.Equal(in, out) {
		t.Fatalf("round trip diferente: %v != %v", in, out)
	}
}

func TestOpenWrongKeyFails(t *testing.T) {
	content, err := Seal(gonostr.GeneratePrivateKey(), &syncv1.Snapshot{DeviceId: "x"})
	if err != nil {
		t.Fatal(err)
	}
	if err := Open(gonostr.GeneratePrivateKey(), content, &syncv1.Snapshot{}); err == nil {
		t.Fatal("decifrar com outra chave deveria falhar")
	}
}

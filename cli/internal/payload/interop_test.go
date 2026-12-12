package payload

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"google.golang.org/protobuf/encoding/protojson"
	"google.golang.org/protobuf/proto"

	"dl_news/cli/internal/protocol/syncv1"
)

// Vetor compartilhado com app/test/sync/payload_interop_test.dart: cada
// lado decifra o conteúdo gerado pelo outro (SPEC §16).
var interopPath = filepath.Join("..", "..", "..", "shared", "testdata", "payload_interop.json")

type interopVector struct {
	Comment     string          `json:"comment"`
	SecretKey   string          `json:"secret_key"`
	Changeset   json.RawMessage `json:"changeset"`
	GoContent   string          `json:"go_content"`
	DartContent string          `json:"dart_content"`
}

func loadInterop(t *testing.T) (*interopVector, *syncv1.Changeset) {
	t.Helper()
	data, err := os.ReadFile(interopPath)
	if err != nil {
		t.Fatal(err)
	}
	v := &interopVector{}
	if err := json.Unmarshal(data, v); err != nil {
		t.Fatal(err)
	}
	want := &syncv1.Changeset{}
	if err := protojson.Unmarshal(v.Changeset, want); err != nil {
		t.Fatal(err)
	}
	return v, want
}

func TestInteropDecryptsDartContent(t *testing.T) {
	v, want := loadInterop(t)
	if os.Getenv("GEN_INTEROP") == "1" {
		content, err := Seal(v.SecretKey, want)
		if err != nil {
			t.Fatal(err)
		}
		v.GoContent = content
		out, _ := json.MarshalIndent(v, "", "  ")
		if err := os.WriteFile(interopPath, append(out, '\n'), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	for name, content := range map[string]string{"dart": v.DartContent, "go": v.GoContent} {
		if content == "" {
			t.Fatalf("%s_content vazio: regenere com GEN_INTEROP=1", name)
		}
		got := &syncv1.Changeset{}
		if err := Open(v.SecretKey, content, got); err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if !proto.Equal(want, got) {
			t.Fatalf("%s: decodificado difere do esperado:\n%v\n%v", name, want, got)
		}
	}
}

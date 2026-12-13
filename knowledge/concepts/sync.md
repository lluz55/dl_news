---
type: architecture-decision
---

# Sincronização via Nostr

## Decisão

Nostr é tratado como **transporte burro e não confiável**: todo payload é
assinado e cifrado; nenhum relay é fonte de verdade. Dois tipos de evento:

- **Snapshot** (kind `30078`, NIP-78, addressable): estado completo
  compactado, cifrado. Só o mais recente é mantido.
- **Changeset** (kind regular `9411`, `TEMPLATE_CHANGESET_KIND`): deltas
  incrementais desde o snapshot.

**Push:** mutação local → changeset (deltas HLC) → serializado (protobuf) →
cifrado (NIP-44 v2, auto-cifra) → publicado. Periodicamente, um novo
snapshot é publicado e changesets antigos podem ser podados (NIP-09).

**Pull (bootstrap):** cliente novo pede o último snapshot do próprio
`pubkey`, depois changesets desde o timestamp do snapshot; decifra, valida
assinatura, aplica no store local (merge CRDT idempotente); mantém
subscrição ativa para deltas em tempo real.

## Por quê

- Sem servidor central obrigatório — sincroniza entre os dispositivos do
  próprio usuário via relays públicos/privados.
- Merge idempotente (CRDT) tolera relays não confiáveis, reordenação e
  duplicação de eventos.

## Ciclo de vida (quem dirige o engine)

O `SyncEngine` é mecanismo puro (`push`/`pull`/`watchRemoteChanges`); quem
o **dirige** é a camada de providers, espelhando o padrão do chat oculto
(`chatIncomingWatcherProvider`):

- **`deviceSyncProvider`** (`sync/providers.dart`) liga o sync do mesmo dono
  e o mantém vivo enquanto observado — lido uma vez numa tela raiz do
  disfarce (`StoriesScreen`, que fica montada em todas as abas). Sequência:
  `pull` (bootstrap) → `push` inicial (flush de mudanças feitas offline) →
  `watchRemoteChanges` (deltas em tempo real).
- **`StoryStateController`** (`domain/hn/`) é o ponto de entrada das
  mutações do usuário (lido/favorito): persiste local (otimista) e **então**
  publica o changeset — mesmo espírito de `ChatSyncEngine.sendMessage`. A
  publicação é best-effort: offline/relay fora do ar nunca vira erro de UI.
- **Identidade**: o sync recebe um `NostrSigner` (`crypto/nostr_signer.dart`)
  de `ownSignerProvider`, nunca a chave em hex. Android/Linux: `LocalKeySigner`
  sobre `ownKeysProvider` (a chave que o baú reaproveita). Web:
  `connectNip07Signer` (`window.nostr`, exige `nip44`); sem extensão o
  provider dá `null` e o driver desliga o sync em silêncio. NIP-46 seria outra
  implementação de `NostrSigner` (pendente).
- **Store na Web**: IndexedDB via `sqflite_common_ffi_web`
  (`CipheredSqliteCrdt.openWeb`, sem cifra), com `app/web/sqflite_sw.js` e
  `app/web/sqlite3.wasm` gerados por `scripts/setup-web-sqlite.sh` (chamado
  pelo bootstrap; `app/web/` não é versionado). O wasm precisa casar com a
  versão do pacote `sqlite3` no lock — após atualizá-lo, rode o script com
  `--force`. A fábrica é explícita porque `SqliteCrdt.open` detecta
  Web por `dart.library.html`, ausente em builds `--wasm`.

## Onde isso vive no código

`app/lib/sync/` (sync engine, cliente Nostr, pool de relays), espelhado em
`cli/internal/` para a CLI Go (`pull`/`push`/`backup`).

Relacionado: [protocol.md](protocol.md) (schema exato), [security.md](security.md)
(cifra e modelo de confiança).

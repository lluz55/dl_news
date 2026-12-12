---
type: testing
---

# Convenção de testes

## Decisão

Testes ficam ao lado do que testam, por camada — sem um diretório
`integration/` separado ainda (SPEC §16 prevê testes de integração do fluxo
de sync quando a Fase 4 estiver implementada).

| Camada | Onde | Convenção |
|--------|------|-----------|
| Domínio/dados (Dart) | `app/test/data/` | `*_test.dart`, um arquivo por classe testada (ex.: `item_local_repository_test.dart` para `ItemLocalRepository`) |
| Widgets/UI (Dart) | `app/test/widget/` | `testWidgets`, nomeia o cenário em português (ex.: `'medium (tablet) mostra NavigationRail'`) |
| Sync/rede (Dart) | `app/test/sync/` | Sem WebSocket real: injeta um `channelFactory` fake em `RelayPool` (ver `relay_pool_test.dart`) — mesma técnica se aplicar a `SyncEngine`/`Nip44Cipher`/`EventVerifier` quando saírem de `Unimplemented*` |
| CLI (Go) | ao lado do pacote, `*_test.go` | `TestFuncName` padrão Go; roda via `go test ./...` |
| Paridade de protocolo (constantes) | `scripts/check-protocol-parity.sh` | Compara `kinds.dart`↔`kinds.go` por nome/valor — roda no CI, não precisa de `flutter test`/`go test` |
| Interop Dart↔Go (payload) | existe | Vetor compartilhado `shared/testdata/payload_interop.json`: `cli/internal/payload/interop_test.go` e `app/test/sync/payload_interop_test.dart` decifram o payload gerado pelo outro lado (SPEC §16). Regerar com `GEN_INTEROP=1`. Proto3 no Dart distingue "0 explícito" de ausente no `==` — o fixture omite zeros |

## Armadilha: `pumpAndSettle()` com spinner indeterminado

`ItemsScreen` mostra um `CircularProgressIndicator` enquanto `itemsProvider`
não emite o primeiro valor. Um `CircularProgressIndicator` roda uma animação
**indeterminada** (ticker que
nunca para sozinho) — qualquer árvore de widgets que o contenha faz
`tester.pumpAndSettle()` travar indefinidamente até estourar timeout, mesmo
que os dados por trás resolvam rápido. Não é deadlock do app: é
incompatibilidade conhecida entre spinners indeterminados e
`pumpAndSettle()`.

Em `app/test/widget/adaptive_nav_test.dart`, a shell de navegação (o que o
teste verifica) já está montada e estável bem antes do primeiro valor do
`itemsProvider` chegar — a correção foi trocar `pumpAndSettle()` por alguns
`pump()` com frames explícitos, sem esperar o spinner sumir. Regra geral:
**nunca `pumpAndSettle()` numa árvore que pode conter um indicador de
progresso indeterminado** — pump explícito, ou espere por um finder
específico do que o teste realmente precisa (não pelo "settle" da árvore
inteira).

## Armadilha: canal fake não dispara `onDone` a tempo de pegar bugs de fechamento

`relay_pool_test.dart` injeta `channelFactory` (convenção da tabela acima) e
nunca pegou um bug real em `RelayPool.close()`: o `for (final channel in
_channels.values)` que fecha cada canal mutava esse mesmo mapa no meio da
iteração, porque `sink.close()` num `WebSocketChannel` **real** dispara
`onDone` (que faz `_channels.remove(url)`) cedo o bastante para estourar
`Concurrent modification during iteration` — o `FakeWebSocketChannel` dos
testes não fecha com essa mesma sincronia, então a suíte normal passava
limpo com o bug presente. Só apareceu rodando contra um relay público de
verdade (ver [security.md](security.md), verificação do chat entre duas
identidades). Corrigido iterando uma cópia (`_channels.values.toList()`).
Regra geral: bugs de **ciclo de vida de conexão** (close/reconnect/erro) são
a categoria mais provável de escapar da convenção "sem WebSocket real" desta
tabela — se for mexer em `RelayPool.connect()`/`close()`, vale um teste
manual pontual contra um relay real antes de confiar só no fake.

## Onde isso vive no código

`scripts/perf-check.sh` não roda testes (isso é `dart analyze`/`flutter
test`/`go test`, ver `AGENTS.md` → Comandos). `scripts/list-todos.sh` ajuda a
achar código ainda stub (`TODO(fase-N`) que não vale a pena testar de verdade
ainda — teste o contrato/interface (`Nip44Cipher`, `EventVerifier`), não a
implementação `Unimplemented*`.

Relacionado: [architecture.md](architecture.md), [performance.md](performance.md).

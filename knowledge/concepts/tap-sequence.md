---
type: security
---

# Tap Sequence (autenticação por toques na navbar)

## Decisão

Substituir o pattern lock 3×3 (Android) por uma sequência de toques nos
itens da barra de navegação como método de entrada para o baú oculto em
Android. Desktop/web continuam com keyboard sequence existente.

Motivação: o pattern lock 3×3 é um sinal visual óbvio de "modo seguro" —
qualquer pessoa que veja a tela do celular reconhece um grid de pontos como
tela de desbloqueio. Toques na navbar são indistinguíveis de navegação normal
para um observador casual.

## Como funciona

### Trigger

Triple-tap no item Settings da navbar (mesmo gatilho do sistema anterior,
já existente em `AdaptiveScaffold`). Ao ativar:
- App entra em **listening mode** (navegação normal suprimida nos 3 itens)
- Navega para Settings (comportamento normal do terceiro toque)

### Entrada da sequência

No primeiro toque em qualquer item da navbar durante o listening mode:
- **Recording dot** aparece: ponto de 2-3px no canto inferior direito da
  navbar (estático, sem animação, propositalmente quase imperceptível)
- **Timer de 2 segundos** inicia (tempo total, desde o primeiro toque)
- Cada toque em item da navbar adiciona o índice do item (0, 1, 2) ao
  buffer circular
- Se o timer expirar antes de N toques: buffer descartado, recording dot
  some, volta a navegação normal. Usuário precisa re-trigger com triple-tap.
- Se N toques completarem dentro de 2s: sequência é processada

### Saída do listening mode

- Sequência completa (N toques) → processa → volta à navegação normal
- Timer expira → silenciosamente volta à navegação normal
- Triple-tap durante listening mode → não faz nada (evita loop)

### Tamanho da sequência (N)

Configurável durante o setup, faixa 4-8 toques. Armazenado no hidden database
(junto com outras configs do vault), nunca no AppDatabase do disfarce.

### Espaço de símbolos

3 items na navbar → 3 símbolos possíveis (índices 0, 1, 2). O espaço total
é 3^N combinações:

| N  | Combinações |
|----|-------------|
| 4  | 81          |
| 5  | 243         |
| 6  | 729         |
| 7  | 2187        |
| 8  | 6561        |

O setup valida que reveal e panic são diferentes entre si (mesma checagem
do sistema anterior).

### Visual indicator

**Recording dot**: ponto de 2-3px no canto inferior direito da navbar.
Aparece no primeiro toque da sequência, desaparece quando o buffer completa
ou o timer expira. Cor: `colorScheme.primary` com alpha ~30% — visível
apenas para quem sabe o que procurar. Sem animação (estático on/off).

## Setup

Fluxo de configuração inicial do vault (`VaultSetupScreen`):
- Card de instrução semi-transparente sobre a navbar real
- Usuário toca na navbar de verdade (navegação suprimida)
- 4 fases: revealEntry → revealConfirm → panicEntry → panicConfirm
- Mesmas validações (mismatch, reveal≠panic) do sistema anterior
- Ao salvar: `VaultProvisioning.setup()` com `encodePatternSequence` para
  bytes canônicos (reutiliza o encoding existente — a sequência de índices
  [0,1,2] é uma lista de ints como o pattern lock já produzia)

## Unlock

Após triple-tap no Settings (vault já configurado):
- Listening mode ativado
- Recording dot + timer de 2s
- Sequência capturada → `VaultUnlockController` tenta derivar reveal + panic
  keys (excluída a exit key — exit sequence removida)
- Se reveal bater: push navigation para `ConversationsScreen` (transição normal,
  não troca de MaterialApp)
- Se panic bater: `PanicWipe` (mesmo fluxo existente)
- Nenhum match: silêncio (sem feedback de erro)

### Mudança na transição de unlock

Diferente do sistema anterior (que trocava o `MaterialApp` inteiro via
ProviderScope), o unlock agora faz push navigation normal para a tela do
baú. A rota do baú é protegida por um redirect que checa
`hiddenVaultStateProvider` — só acessível quando `HiddenVaultUnlocked`.

Isso requer:
- Rota `/hidden/contacts` no `appRouter`, com redirect guard
- `hiddenVaultStateProvider` como `refreshListenable` do GoRouter
- Manter o `ProviderScope` com overrides para `hiddenDatabaseProvider` e
  `ownNostrKeysProvider` — provalvemente via um widget pai que envolve as
  rotas protegidas

## Onde no código

| Arquivo | Papel |
|---------|-------|
| `app/lib/ui/nav/adaptive_scaffold.dart` | Triple-tap + listening mode state + recording dot + intercept de taps |
| `app/lib/ui/screens/hidden/vault_setup_screen.dart` | Setup flow (4 fases) com overlay + navbar real |
| `app/lib/crypto/secret_trigger/sequence_buffer.dart` | Buffer circular reutilizado (timer muda de 3s→2s) |
| `app/lib/crypto/secret_trigger/sequence_length.dart` | `secretSequenceLength` passa a ser configurável (default 6) |
| `app/lib/crypto/secret_trigger/vault_unlock_controller.dart` | Mesmo, mas sem exit key derivation |
| `app/lib/main.dart` | Keyboard sequence para desktop/web (inalterado) |
| `app/lib/ui/router.dart` | Rota protegida `/hidden/contacts` + redirect guard |

## Relacionado

- [security.md](security.md): visão geral das três sequências que agora são
  duas (exit removida) + fundamentos de cifra
- [architecture.md](architecture.md): camada de UI + estado (Riverpod)

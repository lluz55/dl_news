---
type: security
---

# Segurança: chaves, cifra e modelo de confiança

## Gestão de chaves (a decisão mais crítica)

A chave secreta Nostr **é** a identidade **e** a chave de cifra. Vazou =
comprometeu tudo.

| Plataforma | Estratégia |
|------------|------------|
| Android | Android Keystore via `flutter_secure_storage` |
| Linux | Keyring do SO (libsecret) via `flutter_secure_storage` |
| Web | App **nunca** guarda a chave: NIP-07 (extensão, implementado via `NostrSigner`) ou NIP-46 (assinador remoto/bunker, pendente) |

A chave do SQLCipher deriva de segredo no storage seguro — nunca em texto
plano no disco. NIP-46 é recomendado como opção mesmo em desktop/mobile.

## Cifra e integridade

- Todo payload sincronizado: NIP-44 v2 (ChaCha20 + HMAC), auto-cifra.
- Assinatura Schnorr (secp256k1) verificada em todo evento recebido.
- Banco local cifrado em repouso (SQLCipher).

## Modelo de confiança

Relays não são confiáveis: não veem conteúdo (cifrado), não podem forjar
eventos (assinatura), no máximo omitem/atrasam. Mitigar com múltiplos
relays; preferir relays autenticados (NIP-42) para reduzir exposição de
metadados. `RelaysScreen` (SPEC §7.3) testa conectividade e busca metadados
NIP-11 (`RelayProbe`) — puramente informativo/efêmero, nunca persistido.

## Modo seguro: duas sequências secretas, nunca comparadas

O baú oculto (SPEC do disfarce) reconhece **duas** sequências secretas
independentes (exit sequence removida — o lock por inatividade é suficiente
para travar sem apagar), cada uma testada só por tentativa de abrir um
arquivo cifrado com a chave derivada dela (`VaultKeyDerivation`, Argon2id,
`VaultUnlockController` deriva as duas em paralelo a cada sequência
completa) — a sequência em si nunca é comparada/guardada em lugar nenhum:

| Sequência | Efeito ao "acertar" | Testada abrindo |
|-----------|---------------------|-----------------|
| Revelação | Desbloqueia o baú (`HiddenDatabase`) | `hidden_database.dart` |
| Pânico | Wipe físico irrecuperável (`PanicWipe`) | `PanicCanary` |

### Método de entrada por plataforma

| Plataforma | Método |
|------------|--------|
| Android | **Tap sequence** na navbar (3 itens: Stories, Favorites, Settings). Triple-tap no Settings ativa listening mode; N toques (configurável 4-8) dentro de 2s formam a sequência. Ver [tap-sequence.md](tap-sequence.md). |
| Desktop/Web | **Keyboard sequence** (6 teclas, hardware keyboard) — inalterado. |

As duas sequências são configuradas juntas em `VaultSetupScreen`
(revelação → pânico). `VaultUnlockController` tenta reveal + panic em cada
sequência completa (exit key não é mais derivada).

`PanicCanary` usa `SecretCanaryFile` (lógica SQLCipher-canário
compartilhada — `ExitCanary` removido junto com a saída rápida).

## Modo seguro: timeout de auto-bloqueio configurável

Dois modos mutuamente exclusivos (`VaultLockMode`, nunca os dois ativos ao
mesmo tempo) controlam quando o baú tranca sozinho, além do fechamento
agressivo por perda de foco (`didChangeAppLifecycleState`):

- **Inatividade** (`VaultLockMode.inactivity`, padrão): reseta a cada
  toque/tecla — `VaultInactivityGuard` com `mode: inactivity`.
- **Contínuo** (`VaultLockMode.continuous`): tranca um tempo fixo depois de
  desbloquear, **sem** resetar com uso — mesmo widget, `mode: continuous`
  desliga o reset.

Configurável em `VaultSecuritySettingsScreen` (só alcançável de dentro do
baú, ícone em `ConversationsScreen` — nunca por rota do disfarce). Persistido
**dentro do `HiddenDatabase`** (tabela `vault_lock_settings`, cifrada),
nunca no `AppDatabase` do disfarce — do contrário a própria existência de
"configuração de modo seguro" vazaria para quem examina o banco visível.

## Compartilhamento de chave por QR: contato x vinculação de dispositivo

Duas operações bem diferentes em risco, ambas via QR (`qr_flutter` para
gerar, `mobile_scanner` para ler):

- **Adicionar contato** (`MyConnectionScreen`/`ConversationsScreen`): o QR
  carrega só a **npub** (chave pública) — baixo risco, equivalente a
  compartilhar um endereço.
- **Vincular dispositivo** (`DeviceSyncExportScreen`/
  `DeviceSyncImportScreen`, dentro de `VaultSecuritySettingsScreen`): o QR
  carrega a **nsec** (chave secreta) — mesmo segredo de
  "Gestão de chaves" acima, é o que faz sync entre dispositivos do dono
  funcionar (`ownKeysProvider`/[sync.md](sync.md) — dois dispositivos só
  compartilham histórico se tiverem a mesma chave). Por isso:
  - Export exige um toque explícito ("toque para revelar") antes de
    desenhar o QR — nunca aparece já visível ao abrir a tela.
  - Import pede confirmação explícita antes de gravar (destrutivo: troca a
    identidade deste dispositivo via `KeyManager.save`, sobrescrevendo o
    que já estava no storage seguro) e tranca o baú depois de trocar a
    chave, forçando um novo `loadOrCreate()` na próxima vez que
    `_handleUnlockAttempt` (`main.dart`) rodar.

`mobile_scanner` só tem backend nativo em Android/iOS/macOS/Web — Linux
desktop cai automaticamente para a entrada manual já existente em todo
fluxo (`qrScanSupported` esconde o botão de escanear, nunca remove a
alternativa de colar/digitar). Custo aceito conscientemente: o backend
Android do `mobile_scanner` depende do ML Kit do Google (modelo de
detecção de barcode bundlado, `libbarhopper_v3.so` + `.tflite`), ~5.8MB
fixos por ABI que empurraram o orçamento de `scripts/check-apk-size.sh` de
25 para 32MB — decisão deliberada por leitura mais robusta em vez de trocar
por uma lib ZXing mais leve.

### Adicionar contato é assimétrico — só uma ponta precisa escanear

"Adicionar contato" é uma operação **local e unidirecional**: escanear o QR
de alguém só grava a pubkey dela na sua própria `chat_contacts`, nunca
avisa a outra ponta. Isso poderia sugerir que as duas pessoas precisam
escanear o QR uma da outra para conversar nos dois sentidos — **não é o
caso**: basta uma ponta conhecer a pubkey da outra para a conversa nascer
nos dois sentidos, porque nenhuma das operações de enviar/receber consulta
`chat_contacts` (`ChatSyncEngine.sendMessage`, `ChatLocalRepository.
ensureThreadWith`/`saveMessage` — ver `chat_local_repository.dart`).

Fluxo mínimo (A escaneia, B nunca escaneia nada):

1. **A** escaneia o QR/npub de **B** e manda uma mensagem.
2. Do lado de **B**, `ChatSyncEngine.watchIncoming` (sempre ativo enquanto o
   baú está aberto, via `chatIncomingWatcherProvider`, **independente de B
   ter contatos**) decifra o gift wrap NIP-17 — a entrega não depende de B
   conhecer A antes, só de A saber a pubkey real de B — e chama
   `ensureThreadWith(senderPubkey)` com a pubkey **real** de A extraída da
   mensagem.
3. Como A não é contato salvo de B, essa thread aparece na mesma lista
   única de `ConversationsScreen`
   (`app/lib/ui/screens/hidden/conversations_screen.dart`, ver
   [architecture.md](architecture.md)) que qualquer outra conversa — só o
   título muda (npub abreviada em vez de alias, já que B não tem contato
   salvo pra essa pubkey).
4. B abre a conversa e cai na mesma `ChatThreadScreen`, já com `peerPubkey`
   = pubkey real de A — **B pode responder imediatamente**, sem nunca ter
   escaneado nada nem adicionado A como contato. "Salvar contato" ali é só
   um botão opcional (usa o mesmo `threadId` determinístico de
   `ChatThread.idFor`, então nada precisa ser reenviado).

Isso é o que resolveu o buraco original: antes de existir uma porta de
entrada pra threads de remetentes desconhecidos, a única forma de chegar
em `ChatThreadScreen` era um item da lista de contatos salvos — a mensagem
de alguém que ainda não tinha sido adicionado ficava salva no banco
(`chat_threads`/`chat_messages`) mas **invisível** na UI, sem nenhum aviso,
mesmo que responder já funcionasse por baixo. Uma tela separada
(`PendingConversationsScreen`, badge de contagem à parte) resolveu isso
primeiro; depois foi fundida em `ConversationsScreen` — ver
`knowledge/log.md` 2026-07-21 pelo motivo (duas telas obrigavam conferir
as duas pra saber se uma mensagem chegou).

Verificado de ponta a ponta (duas identidades geradas na hora, dois
`HiddenDatabase` separados, `ChatSyncEngine` real) contra um relay público
de verdade (`wss://relay.damus.io`) — não só por leitura de código.

## Onde isso vive no código

`app/lib/crypto/` (chaves, NIP-44, storage seguro por plataforma,
`secret_trigger/` — sequências e derivação). `app/lib/data/local/hidden/`
(baú, canários, `SecretCanaryFile`, configurações de timeout).
`app/lib/domain/chat/vault_lock_settings.dart`. Input method Android em
`app/lib/ui/nav/adaptive_scaffold.dart` (listening mode, recording dot,
intercept). Detalhes em [tap-sequence.md](tap-sequence.md). Checklist
completo em [SPEC.md §10.5](/SPEC.md#105-checklist-de-segurança).

Relacionado: [sync.md](sync.md), [environment.md](environment.md)
(reprodutibilidade de build como parte da cadeia de suprimentos),
[theming.md](theming.md) (mesmo padrão de settings CRDT, cifrado dentro do
baú em vez do `AppDatabase` do disfarce), [performance.md](performance.md)
(orçamento de tamanho do APK).

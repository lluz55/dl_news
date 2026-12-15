---
type: log
---

# Log de curadoria do conhecimento

Histórico de mudanças relevantes no bundle OKF (`knowledge/`). Cada entrada:
data, o que mudou, por quê.

## 2026-12-10

- **Áudio no Linux**: aprovadas e adicionadas `just_audio_media_kit` +
  `media_kit_libs_linux` (libmpv). Podcast e saída do Kokoro tocam dentro do
  app no Linux (`initLinuxAudioBackend()` no `main`, só Linux); se o backend
  ou a libmpv falhar, o podcast abre no player do sistema e o Kokoro usa
  `pw-play`/`paplay`/`aplay`. Ver `tts.md`.

## 2026-12-09

- **Roadmap do agregador implementado** (13 features, fases A-D; ver
  `roadmap-aggregator.md`). Novos conceitos: `local-index.md` (segundo banco
  SQLite local-only para FTS5/dedupe/offline/estatísticas/IA/ranking/tags —
  o store CRDT assume HLC em toda tabela), `offline-reading.md`, `tts.md`.
  `llm-summaries.md` passou de proposta a implementado (opt-in, aviso de
  privacidade, chave em storage seguro). Schema CRDT v9-v16 (regras, prefs
  offline, `user_feeds`, mídia de podcast, prefs da IA, coleções, `shared`,
  prefs de TTS); banco local-only v1-v7. Dependências novas aprovadas:
  `connectivity_plus`, `file_selector`, `just_audio`, `receive_sharing_intent`,
  `sherpa_onnx` (fixado em ^1.13: a 2.x ignora o espeak-ng do Kokoro),
  `flutter_tts`. `scripts/patch-android-manifest.sh` aplica o intent-filter
  de share (manifest não é versionado). Correção: `SyncEngine.push` não
  republica quando o changeset só tem tabelas vazias.

- `rss-feeds.md` (novo): documenta a aba RSS (catálogo por categoria,
  prefs `rss_categories` v7, parse em isolate, falha isolada por fonte).
  User-Agent do `RssApiClient` deixou de carregar versão hardcoded.
- Agregação RSS agendada (manhã/noite, ajustável), leitor de matéria no app
  com extração de texto e "ler depois" (schema v8, `rss_articles`).
  `llm-summaries.md` (novo): plano de resumo/priorização por LLM — proposta.

## 2026-09-27

- **Redesign de identidade visual** (pedido do usuário: "mais cores, mais
  vivo/moderno/profissional/expressivo"). Três frentes:
  - `design_system.md`: novo `AppCategoryColors` (`ThemeExtension`) — cada
    `FeedSource` e `RssCategory` tem cor própria derivada de escalas OKLCH
    50-900 (`color`/`onColor`/`soft`/`onSoft`), consumida via
    `context.categoryColors`. Badges de score/tabcoins, chips de categoria
    RSS, tabs, cards de onboarding e barras de profundidade de comentários
    passam a usar essas cores. `AppRadioOption` ganhou `color` opcional para
    o ícone.
  - Tipografia: Sora (display/títulos) + Inter (corpo) via `google_fonts`,
    com os 9 TTFs embutidos em `assets/fonts/` e
    `GoogleFonts.config.allowRuntimeFetching = false` em `main.dart` —
    offline-first preservado (SPEC §10). `AppTheme._build` mescla os dois
    (Sora em display/headline/title, Inter em body/label) com letter-spacing
    negativo nos títulos.
  - `StoryTile` ganhou `rank` (1-based): os 3 primeiros colocados do feed HN
    viram medalha ouro/prata/bronze OKLCH com `#posição`.
- Armadilha registrada: testes que constroem `AppTheme` precisam de
  `TestWidgetsFlutterBinding.ensureInitialized()` no `main()` — o
  `google_fonts` carrega as fontes do asset bundle em runtime e sem binding
  inicializado ele lança "Binding has not yet been initialized". Corrigido
  em `test/ui/theme/seed_scale_test.dart`; novo
  `test/ui/theme/app_category_colors_test.dart` cobre distinção de cores e
  contraste WCAG AA de `onColor`/`onSoft` nos dois brilhos.

## 2026-07-11

- Bundle OKF criado junto com o scaffold inicial do template (fundação:
  `flake.nix`, app Flutter, CLI Go, protocolo compartilhado). Conceitos
  iniciais: `environment`, `architecture`, `data-model`, `sync`, `protocol`,
  `security`, `ui-adaptive`, `performance`. Motivo: registrar o "porquê" das
  decisões já tomadas em SPEC.md antes que o código cresça e o contexto se
  perca.
- Adicionados `theming` e `i18n` (SPEC §9.1/§9.2): sistema de temas
  (tokens, Material You via `dynamic_color`) e internacionalização
  (`flutter_localizations`/`intl`, `pt`+`en` desde o início) formalizados
  como requisitos de primeira classe, com wiring real em `app/lib/main.dart`,
  `app/lib/ui/router.dart` e nas telas existentes.
- Adicionado `testing`: convenção de onde cada camada de teste vive e a
  armadilha `pumpAndSettle()` × `CircularProgressIndicator` indeterminado,
  descoberta ao corrigir `app/test/widget/adaptive_nav_test.dart` (o teste
  travava por timeout, não por bug real de sincronização). Motivo: essa
  lição não é óbvia lendo só o código — vale documentar antes que alguém
  reintroduza `pumpAndSettle()` num teste futuro com spinner na árvore.

## 2026-07-13

- `theming.md`: tema passa a ser configurável pelo usuário (modo
  claro/escuro/sistema, seed color, uso de cor dinâmica), variante M3
  Expressive (`DynamicSchemeVariant.expressive`) e novos tokens
  (`AppSpacing.radiusLarge`, `AppStatusColors`). Registrado o erro comum de
  comparar `Color`s de seed por `==` em vez de `.toARGB32()`.
- `security.md`: modo seguro ganhou uma terceira sequência secreta (saída
  rápida — tranca sem apagar, distinta de revelação/pânico) e dois modos de
  timeout de auto-bloqueio mutuamente exclusivos (inatividade x contínuo),
  configuráveis numa tela só alcançável de dentro do baú. Motivo: registrar
  por que o timeout do modo seguro vive cifrado dentro do `HiddenDatabase` e
  nunca no `AppDatabase` do disfarce (vazaria a existência do modo seguro).
- `CipheredSqliteCrdt.open` ganhou `onUpgrade` (faltava para migrar schema
  de bases já existentes sem recriar do zero) — usado por `AppDatabase`
  (`app_preferences`) e `HiddenDatabase` (`vault_lock_settings`).
- `sync.md`: documentado o **ciclo de vida** do sync do mesmo dono, que
  antes existia só como mecanismo (`SyncEngine`) sem ninguém dirigi-lo no
  domínio visível. Registrado quem liga o engine (`deviceSyncProvider`),
  quem dispara o push por mutação (`StoryStateController`, espelhando
  `ChatSyncEngine.sendMessage`) e de onde vem a identidade em escopo raiz
  (`ownKeysProvider`). Motivo: o "onde/quando" do push/pull não é óbvio
  lendo só `sync_engine.dart` (que é mecanismo puro), e o padrão de dirigir
  o engine por um provider de background lido numa tela raiz vale registrar
  para o próximo domínio que precise sincronizar.

## 2026-07-15

- `design_system.md` (novo): decisão de reformular a UI como design system
  por categoria (Radix/Shadcn), M3 como base + override seletivo, e paleta
  OKLCH 50-900 gerada em runtime (cache em memória, curva invertida em
  dark). `AppStatusColors` ganhou warning/danger/info com `on*` por máximo
  contraste WCAG AA. `colorful` do pub.dev descartado (Dart 1). Primeiro
  componente: `AppSegmentedButton<T>`. Registrados erros comuns (getter
  `Color.red` depreciado no Flutter 3.44, `cbrt` ausente em `dart:math`,
  multiplicar por 255 antes de arredondar em linear→sRGB).
- `design_system.md`: 7 categorias (buttons/inputs/surfaces/navigation/
  data-display/feedback/overlay) com um componente-âncora cada, todos em
  `ui/theme/components/` e validados por `test/ui/theme/components_test.dart`
  (7 testes). `AppSegmentedButton` migrado para todos os `SegmentedButton`
  crus do app (stories, onboarding, favorites, settings×2) e o `TabBar`
  HN/TabNews do `StoriesScreen` substituído por ele.
- `security.md`: compartilhamento de chave por QR (`qr_flutter` +
  `mobile_scanner`), duas telas distintas por nível de risco — QR de
  contato carrega só a npub (`MyConnectionScreen`, mais o botão de
  escanear em `ContactsScreen`), QR de vinculação de dispositivo carrega a
  nsec (`DeviceSyncExportScreen`/`DeviceSyncImportScreen`, novas, dentro de
  `VaultSecuritySettingsScreen`). `KeyManager` ganhou `save()` para o fluxo
  de import sobrescrever a chave local. Motivo do orçamento de APK subir de
  25 para 32MB em `scripts/check-apk-size.sh`: o backend Android do
  `mobile_scanner` depende do ML Kit do Google (modelo de barcode
  bundlado), ~5.8MB fixos por ABI — decisão deliberada (robustez de leitura
  > tamanho) em vez de trocar por uma lib ZXing mais leve.

## 2026-07-17

- `tap-sequence.md` (novo): método de entrada por toques na navbar para o
  baú oculto no Android, substituindo o pattern lock 3×3. Decisões de
  domínio definidas via grilling + domain-modeling:
  - Triple-tap no Settings ativa listening mode in-place (sem dialog)
  - Recording dot (2-3px, canto inferior direito) como único indicador
  - Timer total de 2s desde o primeiro toque (não inactivity reset)
  - Tamanho N configurável (4-8) no setup
  - Duas sequências apenas: reveal + panic (exit removida)
  - Desktop/web continuam com keyboard sequence existente
  - Transição de unlock muda de app swap para push navigation normal
- `security.md`: atualizado para refletir a mudança — duas sequências em
  vez de três (exit removida), tabela de método de entrada por plataforma
  (Android: tap-seq, desktop/web: keyboard), cross-link para
  `tap-sequence.md`. `ExitCanary` removido junto com saída rápida.
  Motivo: pattern lock 3×3 é sinal visual óbvio de "modo seguro"; toques
  na navbar são indistinguíveis de navegação normal.

## 2026-07-20

- `security.md`: nova seção documentando que "adicionar contato" é
  unidirecional (só grava localmente, nunca avisa a outra ponta) — antes
  disso ser explicado, mensagens de remetentes ainda não adicionados
  chegavam e ficavam salvas (`ensureThreadWith`), mas invisíveis, porque a
  única porta de entrada pra `ChatThreadScreen` era um item de
  `ContactsScreen`. Nova `PendingConversationsScreen`
  (`app/lib/ui/screens/hidden/pending_conversations_screen.dart`) lista
  essas threads via `chatPendingThreadsProvider` (novo, deriva
  `chatThreadsProvider` − `chatContactsProvider` por pubkey do par);
  `ContactsScreen` ganhou um ícone com badge de contagem apontando pra ela.
  `ChatThreadScreen` passou a resolver o título pelo contato salvo (quando
  existe) e ganhou um botão "salvar contato" para threads pendentes — como
  `ChatThread.idFor` é determinístico, salvar o contato reaproveita a
  mesma thread já criada ao receber a mensagem, sem precisar reenviar
  nada. Motivo: descoberto ao investigar um relato de "mandei mensagem do
  Android e não chegou no Linux" — a mensagem tinha chegado, só não tinha
  como ser vista.

## 2026-07-21

- `security.md`: corrigida seção sobre contato assimétrico — a frase "duas
  pessoas só conseguem conversar nos dois sentidos hoje se cada uma
  escanear o QR da outra" estava desatualizada desde `PendingConversationsScreen`
  (2026-07-20): nenhuma operação de enviar/receber consulta `chat_contacts`,
  então basta uma ponta escanear para a conversa nascer nos dois sentidos —
  quem recebe descobre a pubkey de quem escreveu pela própria mensagem e
  responde direto de `PendingConversationsScreen`, sem escanear nada.
  Verificado de ponta a ponta com um teste manual pontual (duas identidades
  geradas na hora, `ChatSyncEngine` real, relay público de verdade
  `wss://relay.damus.io`), não só por leitura de código.
- `security.md`: investigado um relato "Android escaneou o QR do Linux e
  mandou mensagem, não chegou no Linux" — **não era bug**. Sondando os
  relays default diretamente (fora do app) o evento kind 1059 já estava lá,
  endereçado à pubkey certa; instrumentando `ChatSyncEngine`/`RelayPool` com
  logs temporários (removidos depois), confirmou-se que a mensagem chegava,
  decifrava e salvava normalmente assim que o cofre era destrancado e
  `ContactsScreen` reaberta — só apareceu em **Conversas pendentes**, nunca
  em Contatos (comportamento correto, ver entrada de 2026-07-20). Causa
  raiz real do relato: a subscrição (`watchIncoming`) só existe enquanto o
  cofre está destrancado; com o cofre trancado (auto-lock ou nunca aberto),
  não há escuta — a entrega é **retroativa**, via `REQ` sem `since` que o
  relay responde com o histórico retido, disparada de novo só quando o
  cofre é reaberto. Ou seja, "chegou em background" hoje significa "o relay
  guardou e entrega na próxima vez que o app reabrir a subscrição", não
  push em tempo real de app fechado — comportamento aceito como correto
  para este modelo (sem servidor/push central). Motivo de registrar:
  economiza uma re-investigação idêntica da próxima vez que alguém reportar
  "mensagem não chegou" sem checar antes se reabriu Contatos com o cofre
  destrancado.
- `testing.md`: novo item de armadilha — `relay_pool_test.dart` (canal fake)
  nunca pegou um bug real em `RelayPool.close()` (`app/lib/sync/nostr/relay_pool.dart`):
  fechar um `WebSocketChannel` real dispara `onDone` (que remove do mapa
  `_channels`) cedo o bastante para quebrar o `for` que itera esse mesmo
  mapa (`Concurrent modification during iteration`) — só apareceu contra um
  relay real, corrigido iterando uma cópia (`_channels.values.toList()`).
  Motivo: registrar que bugs de ciclo de vida de conexão são a categoria
  mais provável de escapar da convenção "sem WebSocket real".
- `security.md`: `ContactsScreen` e `PendingConversationsScreen`
  fundidas numa única `ConversationsScreen`
  (`app/lib/ui/screens/hidden/conversations_screen.dart`) — lista única de
  conversas (contato salvo ou não), ordenada por atividade recente, com
  prévia da última mensagem, no estilo WhatsApp/Telegram.
  `ChatLocalRepository.watchThreads()` mudou o `ORDER BY` de `created_at`
  para `COALESCE(MAX(sent_at) do thread, created_at) DESC`, senão uma
  conversa ativa mas antiga nunca subiria na lista. `chatPendingThreadsProvider`
  removido (a lista já é `chatThreadsProvider` inteiro); o botão "adicionar
  contato" agora navega direto pra `ChatThreadScreen` depois de salvar, pra
  um contato novo sem mensagem ainda aparecer na lista (senão não tinha
  como chegar nele, já que a lista só mostra threads existentes). L10n:
  `hiddenContactsTitle`/`hiddenContactsEmpty` viraram
  `hiddenConversationsTitle`/`hiddenConversationsEmpty`; `hiddenPending*`
  removidas. Motivo: usuário reportou que checar duas telas separadas pra
  saber se uma mensagem chegou era ruim — a fusão veio do próprio relato
  de "mensagem não chegou" desta mesma sessão (2026-07-21, acima), que só
  aparecia em Pendentes e nunca em Contatos.

## 2026-07-22

- `design_system.md`: paleta de seed expandida de 8 para 18 cores
  (purple, cyan, lime, fuchsia, orange, yellow, rose, sky, blueGrey, teal
  alias). `AppStatusColors` ganhou 3 novas cores semânticas: `neutral`
  (blueGrey 600 — estados inativos), `urgent` (red 800 — alertas críticos,
  mais escuro que danger), `note` (blue 500 — informação suave, mais claro
  que info). Todas com `on*` por máximo contraste WCAG AA.
- `theming.md`: adicionado `AppTheme.highContrast` (tema WCAG AAA) e
  `useHighContrast` em `ThemeSettings` — aumenta contraste, bordas e peso de
  fonte. Schema DB migrado de v4→v5 (`use_high_contrast` column).
- `AppTheme.highContrast`: derivado de light/dark base, faz override seletivo
  de primary (boost +15%), onSurface (preto/branco puro), outline, card
  borders (2dp), font weights (w700/w800). Funciona em ambos os brilhos.
- Testes: `seed_scale_test.dart` ganhou grupos para paleta expandida, novas
  cores semânticas e high contrast theme. `theme_settings_local_repository_test.dart`
  ganhou testes para `setUseTrueDark` e `setUseHighContrast`.

## 2026-07-16

- `design_system.md` (revisão via grilling + domain-modeling): `AppSegmentedButton<T>`
  é substituído por `AppToggleGroup<T>` (pill group estilo Shadcn, borda +
  radius, sem o "track" M3) — o `SegmentedButton` M3 "parecia M3 demais" e não
  combinava com o sistema Radix/Shadcn. Motivo das decisões de domínio:
  - `AppToggleGroup<T>` é **só select** (sem modo `nav`): o `StoriesScreen`
    usava o segmented como "tabs", mas são 2 opções do mesmo enum `FeedSource`,
    não navegação. `StoriesScreen` **volta a um `TabBar` real** (categoria
    `navigation`), ligado ao mesmo estado `feedSource` das settings.
  - Seleção binária entre opções **nomeadas** (`FeedSource`, `_FavFilter`:
    HN vs TabNews) continua no `AppToggleGroup<T>` (2 itens) — **não** é
    `AppSwitch`. `AppSwitch` fica para boolean on/off verdadeiro (outras telas).
  - **Âncora única relaxada** na categoria `buttons`: `AppToggleGroup<T>` e
    `AppSwitch` coexistem; o padrão declarativo (tokens de tema) vale para
    ambos e pros outros 6 componentes.
- **Remodelação Adaptativa e Redesenho de Seletores (Grilling adicional):**
  - **Barra lateral colapsável/expansível (tablet+):** introduzida alternância dinâmica nas telas medium/expanded entre `NavigationDrawer` (expandida - largura 280dp) e `NavigationRail` (colapsada - apenas ícones), gerenciada pelo provider em memória `sidebarExpandedProvider` e alternada por botões correspondentes.
  * **Modais adaptativos (tablet+):** atualizadas as funções helper `showSettingsSheet` e `showAppBottomSheet` para abrir um `Dialog` Material 3 centralizado com botão close em telas tablet+ (`>= 600dp`), e continuar abrindo `showModalBottomSheet` em telas compactas (mobile).
  * **Redesenho de seletores (AppRadioGroup):** substituído o `AppToggleGroup` de chips por `AppRadioGroup` (grupo vertical de `RadioListTile`s) em todas as telas (Configurações, Onboarding e Filtro de Favoritos) para manter consistência e acessibilidade visual absoluta.
- **Reformulação do Cofre (Páginas do Baú Oculto) e Suporte a Android:**
  - **Suporte a Gestos (Swipes) no Android:** Atualizada a tela de configuração inicial do cofre (`app/lib/ui/screens/hidden/vault_setup_screen.dart`) para suportar a gravação e confirmação de sequências de **deslizes (swipes)** no Android. Adicionada uma área de toque ("Secret Touchpad") centralizada e sutil para realizar os gestos no Android.
  - **Gatilho de Entrada Secreto:** Adicionada a detecção de **dois toques** no item de Configurações (Settings) na barra/menu de navegação principal (`app/lib/ui/nav/adaptive_scaffold.dart`) para abrir a tela de configuração inicial do cofre se ainda não estiver configurado.
  - **Design Premium e Limpo:** A interface das telas de configuração e de configurações de segurança (`app/lib/ui/screens/hidden/vault_security_settings_screen.dart`) foi reformulada para usar M3 com cartões elevados (`Card`), `RadioGroup` integrado para auto-bloqueio, e localização i18n completa para strings normais e de deslize de gestos.
- **Otimização de Performance, Paridade de Protocolo e Correção do Orçamento Web:**
  - **Paridade de Protocolo:** Adicionadas as constantes de kinds do NIP-17 (`Nip17RumorKind`, `Nip17SealKind`, `Nip17GiftWrapKind`) a [kinds.go](/cli/internal/protocol/kinds.go) para alinhar com [kinds.dart](/app/lib/sync/nostr/kinds.dart) e passar na checagem estática de paridade.
  - **Otimização Flutter:** Corrigidos 33 warnings de performance do Dart Analyze referentes ao uso de `const` nos construtores em vários arquivos (ex: `story_detail_screen.dart`, `story_tile.dart`, `tabnews_comment_tile.dart` e `tabnews_post_tile.dart`).
  - **Migração Riverpod:** Atualizado o teste de navegação adaptativa em `adaptive_nav_test.dart` substituindo o método obsoleto `overrideWithProvider` pelo moderno `overrideWith`.
  - **Orçamento e Verificação do Web Bundle:** Refatorada a lógica em [check-web-bundle.sh](/scripts/check-web-bundle.sh) para calcular a transferência de rede baseada no pior caso real de um único usuário (uma vez que os múltiplos builds de CanvasKit e SkWasm gerados pelo compilador são mutuamente exclusivos). O orçamento padrão `WEB_BUDGET_KB` foi redefinido para 4608 KB (4.5 MB) para alinhar-se à realidade do Flutter 3.44 que removeu suporte ao renderizador HTML legado, mantendo apenas renderizadores WASM/CanvasKit mais pesados por padrão.

## 2026-12-09

- `roadmap-aggregator.md` (novo): plano das features 2, 3, 6, 7, 8, 9, 11, 12, 14, 16, 20, 23, 24 em fases A–D, com pesquisa de TTS offline pt-BR (recomendação: sherpa_onnx + Kokoro int8, fallback TTS do sistema).
- 2026-12-10: Kokoro pt-BR aprovado após amostras; mantido no Android, orçamento de APK 32→70 MB. `mpv-unwrapped` no flake (libmpv para just_audio_media_kit no Linux) e `platforms-android-37-0` (receive_sharing_intent 1.9). `check-apk-size.sh` passa a medir o release arm64.

## 2026-12-12

- CLI Fase 4/5: `pull`/`export` verificam assinatura+autor, decifram NIP-44 e decodificam protobuf; `push` (Changeset) e `import` (Snapshot, exige `--yes`) leem protojson, cifram e publicam. Envelope em `cli/internal/payload` igual ao do app (base64 do protobuf antes do NIP-44). Bindings Go (`cli/internal/protocol/syncv1`) passam a ser versionados — o build Nix da CLI não roda `protoc`. Teste de interop cruzado Dart↔Go com vetor em `shared/testdata/payload_interop.json` ([testing.md](concepts/testing.md)).
- Fase 3 (Web): store local em IndexedDB (`sqflite_common_ffi_web`, fábrica explícita para funcionar em `--wasm`; `web/sqflite_sw.js` + `web/sqlite3.wasm` gerados por `scripts/setup-web-sqlite.sh`, com o wasm casando com o `sqlite3` do lock) e `NostrSigner` (`LocalKeySigner` / NIP-07) — `SyncEngine` não recebe mais a chave em hex. NIP-46 pendente. Ver [sync.md](concepts/sync.md).
- Orçamento do bundle Web 4608 → 5120 KB, e `check-web-bundle.sh` passa a somar o `sqlite3.wasm` (download real do store Web). Decisão do usuário, 2026-12-13.

## 2026-12-14

- `rss-feeds.md`, `llm-summaries.md`: filtro multi-tema, prioridade de temas, fontes padrão desativáveis/removíveis, fontes regionais (portais e YouTube), capas, navegador interno com explicação e correção do HTTP 400 no Command Code. Schema v17.
- `design_system.md`: visualização em **cards** (variação B compacta
  enriquecida) como opção em todas as abas HN/TabNews/RSS, padrão lista.
  Preferência `feed_view_mode` sincronizada (schema v18), alternância na AppBar
  de Principais e em Configurações → Aparência, resumo de 3 linhas somente com
  dados locais (RSS `summary`/`content`, TabNews `body`, HN `text`) e sem rede
  extra na lista. Propostas visuais em `design/card-view-proposals.html`.

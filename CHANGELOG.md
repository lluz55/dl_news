# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/), versionado
via [SemVer](https://semver.org/). Commits seguem
[Conventional Commits](https://www.conventionalcommits.org/) (ver SPEC §15).

## [Unreleased]

### Added
- Fundação do template: `flake.nix` (devShells `app-linux`/`android`/`cli`),
  scaffold Flutter com navegação adaptativa e lista de exemplo local,
  scaffold da CLI Go, protocolo compartilhado (`shared/proto`), bundle de
  conhecimento OKF (`knowledge/`) e scripts de checagem de performance.
- Sistema de temas configurável (modo claro/escuro/sistema, seed color,
  cor dinâmica) com variante Material 3 Expressive, seção "Aparência" em
  Configurações.
- Tela de gerência de relays (lista, teste de conexão, informações NIP-11,
  adicionar/remover), substituindo o diálogo de texto plano anterior.
- Modo seguro: terceira sequência secreta de saída rápida (tranca na hora,
  sem apagar dados) e timeout de auto-bloqueio configurável com dois modos
  mutuamente exclusivos (inatividade x contínuo).
- Sincronização entre os dispositivos do mesmo dono ligada de ponta a ponta
  (SPEC §7.2): driver de ciclo de vida (`deviceSyncProvider` — bootstrap
  `pull`, push inicial e subscrição de deltas em tempo real) e publicação do
  changeset a cada mutação de estado do usuário (lido/favorito) via
  `StoryStateController`. Auto-cifra NIP-44 com a própria pubkey; desligado
  na Web até NIP-07/NIP-46 (o app não guarda a chave no navegador).

### Changed
- `AppDatabase`/`HiddenDatabase` agora suportam migração de schema
  (`onUpgrade`) via `CipheredSqliteCrdt.open`.

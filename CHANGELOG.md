# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/), versionado
via [SemVer](https://semver.org/). Commits seguem
[Conventional Commits](https://www.conventionalcommits.org/) (ver SPEC §15).

## [Unreleased]

## [0.2.0] - 2026-12-15

### Added
- Aba RSS: filtro por vários temas, "Ver primeiro" (temas e palavras-chave),
  fontes padrão desativáveis/removíveis/restauráveis, capas das matérias e
  fontes regionais de Petrolina e Juazeiro (portais e canais do YouTube).
- Opção de visualização em cards nas abas HN, TabNews e RSS, com resumo de
  3 linhas e miniatura maior; alternância na AppBar e em Configurações →
  Aparência, persistida e sincronizada entre dispositivos.
- Navegador interno para abrir links (Custom Tabs/Safari View), com fallback
  explicado em desktop/Web.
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
- Leitor RSS e telas de detalhe usam o navegador interno e o leitor salva/roda
  o resumo de IA sobre o texto extraído; tela de IA ganhou seletor de modelos.
- Configuração de IA aceita provedores compatíveis com Anthropic (Claude no
  Command Code) e com OpenAI, com retry automático de parâmetros recusados.
- `AppDatabase`/`HiddenDatabase` agora suportam migração de schema
  (`onUpgrade`) via `CipheredSqliteCrdt.open`.

### Fixed
- Erros HTTP de provedores LLM agora trazem o detalhe devolvido pelo servidor
  sem expor a chave de API; provedores que rejeitam `temperature`/
  `response_format` ou usam `/messages` voltam a funcionar.
- Capas e fontes RSS: `image_url` é preservada ao atualizar itens e links
  compartilhados continuam disponíveis no leitor.

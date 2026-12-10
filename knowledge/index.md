---
type: index
---

# Índice do bundle de conhecimento (OKF)

Este bundle documenta **o que existe** no domínio do projeto: modelo de
dados, protocolo de sync, segurança, UI adaptativa e decisões
arquiteturais. Formato: [Open Knowledge Format](https://github.com/GoogleCloudPlatform/openknowledgeformat)
(Markdown + frontmatter YAML). Regras de conformidade em
[SPEC.md §8.1](/SPEC.md#81-conhecimento-do-domínio-em-okf) e validação em
[`scripts/check-okf.sh`](/scripts/check-okf.sh).

Para **como** o agente deve se comportar no repo, ver [AGENTS.md](/AGENTS.md).
Para a especificação-fonte completa, ver [SPEC.md](/SPEC.md).

## Conceitos

| Conceito | Tipo | Resumo |
|----------|------|--------|
| [environment.md](concepts/environment.md) | `architecture-decision` | Por que NixOS/Nix é o ambiente de dev obrigatório; Android SDK via flake input do GitHub |
| [architecture.md](concepts/architecture.md) | `architecture-decision` | Camadas do app (UI → domínio → store local → sync engine → transporte Nostr) e o princípio "UI só fala com o store local" |
| [data-model.md](concepts/data-model.md) | `data-model` | SQLite + `sqlite_crdt`, HLC, LWW por campo, tombstones, SQLCipher |
| [sync.md](concepts/sync.md) | `architecture-decision` | Por que Nostr como transporte burro; fluxo de push/pull; snapshots vs changesets |
| [protocol.md](concepts/protocol.md) | `protocol` | Kinds Nostr, payload protobuf, versionamento de schema (espelha `shared/PROTOCOL.md`) |
| [security.md](concepts/security.md) | `security` | Gestão de chaves por plataforma, NIP-44, modelo de confiança dos relays |
| [tap-sequence.md](concepts/tap-sequence.md) | `security` | Autenticação por toques na navbar (Android), substitui pattern lock 3×3 |
| [ui-adaptive.md](concepts/ui-adaptive.md) | `architecture-decision` | Breakpoints, navegação por form factor, requisitos de UX mobile/tablet/desktop |
| [theming.md](concepts/theming.md) | `architecture-decision` | Sistema de tokens de tema, Material You, light/dark obrigatórios |
| [design_system.md](concepts/design_system.md) | `architecture-decision` | Design system por categoria (Radix/Shadcn), paleta OKLCH 50-900 gerada em runtime, override seletivo no ColorScheme |
| [i18n.md](concepts/i18n.md) | `architecture-decision` | i18n desde a fundação (pt/en), `.arb`, nunca string hardcoded |
| [performance.md](concepts/performance.md) | `architecture-decision` | Orçamentos de performance e como os scripts de checagem os aplicam |
| [rss-feeds.md](concepts/rss-feeds.md) | `architecture-decision` | Aba RSS: agregação agendada manhã/noite, leitor no app, salvar para depois, schema v8 |
| [llm-summaries.md](concepts/llm-summaries.md) | `architecture-decision` | Resumo e priorização de notícias via LLM compatível com OpenAI |
| [roadmap-aggregator.md](concepts/roadmap-aggregator.md) | `plan` | Roadmap 2026-12: 13 features em 4 fases (busca, regras, dedupe, offline, fontes, IA, TTS pt-BR, share) |
| [local-index.md](concepts/local-index.md) | `architecture-decision` | Banco local-only (FTS5, dedupe, offline, estatísticas, IA, ranking, tags): por que fora do store CRDT |
| [offline-reading.md](concepts/offline-reading.md) | `architecture-decision` | Texto + imagens das matérias salvas, orçamento de disco, rede não medida |
| [tts.md](concepts/tts.md) | `architecture-decision` | Leitura em voz alta: voz do sistema + Kokoro offline sob demanda (sherpa_onnx) |
| [testing.md](concepts/testing.md) | `testing` | Onde cada camada de teste vive, convenção de nomes, armadilha `pumpAndSettle()` × spinner indeterminado |

## Arquivos reservados

- `index.md` — este arquivo.
- `log.md` — histórico de curadoria do conhecimento (o que mudou e por quê).

---
type: architecture-decision
---

# Leitura offline completa (#2)

## Decisão

Salvar uma matéria RSS ("ler depois") guarda **texto + imagens** neste
aparelho (`OfflineCache`, `app/lib/domain/offline/offline_cache.dart`):

- **Texto**: sempre baixado ao salvar (pedido explícito do usuário) e gravado
  em `rss_articles.content` (store CRDT, ver [rss-feeds.md](rss-feeds.md)).
- **Imagens**: `extractArticleImages` (og:image + `<img>` da matéria, sem
  ícones/pixels/SVG) → arquivos em `<support>/offline/`, linhas em
  `offline_assets` no banco local-only ([local-index.md](local-index.md)) —
  arquivos são do aparelho, nunca sincronizam.
- **Rede**: imagens só em rede **não medida** quando `offline_unmetered_only`
  (padrão ligado), via `connectivity_plus` (`NetworkPolicy`). Em rede medida
  o item fica salvo só com texto; `prefetchSaved` (após cada agregação)
  completa quando houver Wi-Fi.
- **Orçamento**: `offline_budget_mb` (50–2000, padrão 200). Estourou →
  remove as imagens mais antigas, poupando a da matéria recém-salva.
- Preferências (`offline_budget_mb`, `offline_unmetered_only`) sincronizam
  (schema v10). Tela: Configurações → "Leitura offline" (orçamento, rede,
  espaço usado, limpar imagens).
- **Web**: sem disco/índice local — só o texto é guardado.

Dependência nova: `connectivity_plus` (aprovada em 2026-12-09).

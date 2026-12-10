---
type: architecture-decision
---

# Banco local-only (`dl_news_index.db`): dados derivados e pessoais

## Decisão

Tudo que é **derivado** (recalculável) ou **pessoal e privado** vive num
segundo banco SQLite, `LocalIndexDatabase`
(`app/lib/data/local/local_index_database.dart`), **fora** do store CRDT
([data-model.md](data-model.md)). Motivo: `sqlite_crdt` assume colunas HLC em
*toda* tabela (`getTables()`, `getLastModified()`, `getChangeset()` iteram
sobre todas) — uma tabela FTS ou uma tabela sem `modified` quebraria o
`init()` e entraria nos changesets do sync ([sync.md](sync.md)).

Mesma cifra em repouso (SQLCipher, mesma chave de
`DatabaseCipherKeyManager`, [security.md](security.md)). Versionamento
próprio (`LocalIndexDatabase.schemaVersion`); cada feature sobe a versão e
acrescenta um passo em `_onUpgrade`. Na **Web** não há backend FFI: o banco é
`null` e as features degradam (busca cai para `LIKE` sobre `rss_articles`;
sem estatísticas/ranking/cache de imagens).

| Versão | Tabela | Feature |
|--------|--------|---------|
| 1 | `search_docs` (FTS5; `LIKE` se não houver FTS5) | Busca (#20) |
| 2 | `item_links` (URL canônica, dia, rótulo) | Dedupe (#7) |
| 3 | `offline_assets` | Offline completo (#2) |
| 4 | `read_events` | Estatísticas (#24) — **nunca sai do aparelho** |
| 5 | `llm_notes`, `briefings` | Resumo por IA, digest (#6) |
| 6 | `rank_weights`, `rank_trained` | Ranking pessoal (#9) |
| 7 | `item_tags`, `term_df` | Tags automáticas (#11) |

O que **sincroniza** (store CRDT, versão `AppDatabase._schemaVersion`): regras
(`feed_rules`, v9), prefs de offline (v10), feeds do usuário (`user_feeds`,
v11), mídia de podcast em `rss_articles` (v12), prefs da LLM sem a chave
(v13), coleções (`collections`/`collection_items`, v14), flag `shared` (v15).

## FTS5

`search_docs` tenta `CREATE VIRTUAL TABLE … USING fts5(…, tokenize =
'unicode61 remove_diacritics 2')` — "acao" acha "ação". Se o SQLite/SQLCipher
da plataforma não tiver FTS5, cai para tabela comum e `SearchIndexRepository`
usa `LIKE` por termo (sem remoção de acento). `LocalIndexDatabase.hasFts`
indica o modo; os testes cobrem os dois (`forceNoFts`).

## Alimentação do índice

`SearchIndexer.index()` é chamado: pelo agregador RSS (título+resumo), ao
extrair o texto da matéria (corpo), e quando HN/TabNews carregam itens
(título/URL/autor). Falhas do índice são silenciosas — é conveniência, não
dado primário. `searchBackfillProvider` reconstrói a partir de
`rss_articles` quando o índice está vazio.

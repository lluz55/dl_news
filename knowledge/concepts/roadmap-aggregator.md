---
type: plan
---

# Roadmap do agregador pessoal (2026-12)

> **Status: implementado (2026-12-09), aguardando validação em dispositivo.**
> Features escolhidas pelo usuário em 2026-12-09; ✅ = código + testes
> unitários/widget no repo (sem commit). Notas de cada entrega abaixo;
> armazenamento derivado em [local-index.md](local-index.md).

Pré-requisitos já existentes: abas HN/TabNews/RSS, `article_extractor`,
agendamento RSS ([rss-feeds.md](rss-feeds.md)), favoritos, sync Nostr
([sync.md](sync.md)). O resumo por LLM ([llm-summaries.md](llm-summaries.md))
ainda é **proposta** — #6/#11 dependem dele.

## Fase A — base local (sem dependência nova)

| # | Feature | Notas de design |
|---|---------|-----------------|
| 20 ✅ | Busca full-text | Tabela virtual FTS5 (`items_fts`) sobre título+resumo+texto extraído de todas as fontes; **não sincronizada** (índice derivado, reconstruído local). Checar FTS5 no SQLCipher de cada plataforma. |
| 8 ✅ | Filtros e regras | `FeedRule {source?, kind: mute\|highlight\|minScore, pattern}`; aplicado no repositório (domínio), nunca na UI. Regras sincronizam (são preferência do usuário). |
| 7 ✅ | Deduplicação entre fontes | Chave = URL canônica (sem `utm_*`, `www.`, fragmento, barra final) + fallback por similaridade de título (Jaccard de trigramas ≥ 0,8) no mesmo dia. Card agrupado "discutido em N lugares". Cálculo em `compute`. |
| 2 ✅ | Offline completo | Ao favoritar/"ler depois": extrai texto + baixa imagens para cache local; prefetch só em rede não medida (`connectivity_plus` → **dep. nova**). Orçamento de disco configurável. |
| 24 ✅ | Estatísticas pessoais | Eventos locais (`read_events`: item, fonte, início, duração) — **nunca** sai do dispositivo (sem sync, sem telemetria). Tela com tempo lido, fontes, streak. |

## Fase B — fontes

| # | Feature | Notas |
|---|---------|-------|
| 16 ✅ | OPML import/export | `xml` já é dependência. Importar cria **feeds do usuário** → exige sair do catálogo estático (`rssFeeds`) para uma tabela `user_feeds` sincronizada. Export via `file_selector`/share (**dep. nova**). |
| 12 ✅ | Reddit, Lobsters, Lemmy, Mastodon | Todos via RSS/Atom público (`reddit.com/r/x/.rss`, `lobste.rs/rss`, Lemmy `/feeds/c/x.xml`, Mastodon `@user.rss`/`tags/x.rss`) — reaproveita `RssParser`; só presets no "adicionar fonte". Depende de `user_feeds` (#16). |
| 14 ✅ | YouTube e podcasts | YouTube: `youtube.com/feeds/videos.xml?channel_id=`. Podcast: RSS com `<enclosure>`. Transcrição/resumo fica para depois de #6 (custo/privacidade). Player de áudio → **dep. nova** (`just_audio`), reaproveitado pelo #3. |

## Fase C — inteligência (depende de [llm-summaries.md](llm-summaries.md))

| # | Feature | Notas |
|---|---------|-------|
| 6 ✅ | Digest diário/semanal | Briefing do llm-summaries ampliado para todas as fontes, usando #7 (dedupe) e #8 (regras) como pré-filtro. Agendado como o RSS. |
| 9 ✅ | Ranking pessoal local | Sem LLM: modelo linear/naive Bayes sobre tokens de título + fonte, treinado com favoritos/leitura (#24). Pesos só locais. Score combinável com `llm_score`. |
| 11 ✅ | Tags automáticas e coleções | Tags por palavras-chave locais (TF-IDF) com LLM opcional; coleções = tags manuais sincronizadas nos favoritos. |

## Fase D — plataforma

| # | Feature | Notas |
|---|---------|-------|
| 23 ✅ | Share target | Android: intent-filter `SEND text/plain` → "ler depois" (`receive_sharing_intent` → **dep. nova**). Linux/Web: colar URL (`Ctrl+V` na lista) como equivalente. |
| 3 ✅ | Text-to-speech humanizado | Ver seção abaixo. |

## Notas de implementação (2026-12-09)

Validação: `dart analyze` sem erros; suíte completa 336 passaram / 0
falharam (`flutter test`, Linux). Não medidos: APK/web bundle e síntese real
do Kokoro.

- **#20 busca**: FTS5 no banco local-only (`search_docs`, `remove_diacritics`);
  fallback `LIKE` testado (`forceNoFts`). Indexa RSS (título/resumo/corpo) e
  HN/TabNews ao carregarem. Tela `/stories/search`.
- **#8 regras**: `feed_rules` (CRDT v9), `FeedRuleEngine` no domínio; HN
  silencia no tile (a story só existe depois de carregada), RSS/TabNews na
  lista. Tela em Configurações → Regras de filtro.
- **#7 dedupe**: `canonicalUrl` + Jaccard de trigramas ≥ 0,8 no mesmo dia;
  lista RSS colapsa duplicatas (isolate) e badge "+N" abre a lista de fontes.
- **#2 offline**: [offline-reading.md](offline-reading.md). **#24**:
  `read_events` local, tela em Configurações → Estatísticas.
- **#16/#12/#14**: `user_feeds` (v11) + categorias existentes (o usuário
  escolhe a categoria); presets Reddit/Lobsters/Lemmy/Mastodon/YouTube/podcast;
  `rss_articles.media_*` (v12); player `just_audio` (Linux: `just_audio_media_kit`/libmpv, fallback: player do
  sistema). OPML via `file_selector` (Web: copia para a área de transferência).
- **#6/#9/#11**: [llm-summaries.md](llm-summaries.md) (agora implementado,
  opt-in), digest com pré-filtro de regras+dedupe+ranking, ranking Naive
  Bayes local (`rank_weights`), tags TF-IDF (`item_tags`) e coleções CRDT
  (v14; long-press no tile ou botão no leitor).
- **#23**: Android `receive_sharing_intent` + `scripts/patch-android-manifest.sh`
  (o manifest não é versionado); Linux/Web: botão e Ctrl+V na aba RSS; `shared`
  (v15) mantém o link só em Salvos.
- **#3**: [tts.md](tts.md).

## TTS em pt-BR (pesquisa 2026-12)

Objetivo: voz natural, **offline** (SPEC §10: sem tráfego fora dos
relays/fontes; nuvem de TTS enviaria o texto lido a terceiros).

| Opção | Qualidade pt-BR | Tamanho | Licença | Plataformas |
|-------|-----------------|---------|---------|-------------|
| **Kokoro-82M** via `sherpa_onnx` | Alta (vozes `pf_dora`, `pm_alex`, `pm_santa`) | ~330 MB (fp32) / ~90 MB (int8) | Apache-2.0 | Android, Linux (não web) |
| **Piper** pt_BR (`faber`, `cadu`, `jeff`) via `sherpa_onnx` | Boa, levemente robótica | ~60 MB/voz | GPL-3 no motor original; checar licença por voz | Android, Linux |
| Rápido TTS (21M, pt-BR nativo) | Promissora, 1 voz, projeto novo | 42 MB | Apache-2.0 | Precisaria de exportação ONNX própria |
| TTS do sistema (`flutter_tts` / Web Speech API) | Varia (Google no Android é boa; Linux espeak é ruim) | 0 | — | Todas, inclusive web |

**Recomendação:** `sherpa_onnx` + Kokoro int8 baixado sob demanda (não no
APK), com fallback para o TTS do sistema na web e enquanto o modelo não
baixou. Síntese em isolate, por frase, com fila (lê o resumo ou o artigo
extraído; playlist "ouvir as notícias do dia" após #6).

Fontes: [sherpa_onnx (pub.dev)](https://pub.dev/packages/sherpa_onnx),
[Kokoro local](https://localaimaster.com/blog/kokoro-tts-local-setup),
[rapido-tts](https://huggingface.co/edwixx/rapido-tts),
[comparativo TTS open-source](https://www.bitdoze.com/best-open-source-tts/).

## Decisões (usuário, 2026-12-09)

- Ordem: **Fase A primeiro**, depois B, C, D.
- Dependências novas listadas acima: **aprovadas**, adicionadas só quando a
  fase que as usa começar, com medição de APK/web.
- TTS: **Kokoro opt-in** (download sob demanda com aviso); TTS do sistema
  como padrão/fallback.
- Schema: uma migração por feature.

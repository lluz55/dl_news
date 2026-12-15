---
type: architecture-decision
---

# Aba RSS (feeds agregados)

## Decisão

Terceira fonte de notícias, ao lado de HN e TabNews: feeds RSS/Atom
agrupados por **categoria** (`RssCategory`: petrolina, juazeiro,
tecnologia, inteligenciaArtificial, brasil). O catálogo de fontes é
estático em código (`rssFeeds` em `app/lib/domain/rss/rss_category.dart`) —
adicionar fonte = uma linha; UI e configurações só conhecem categorias.

### Agregação agendada (schema v8)

- Dois horários diários (manhã/noite, padrão 07:00 e 19:00), ajustáveis em
  Configurações → "Horários de atualização". Colunas
  `app_preferences.rss_morning_minutes`/`rss_evening_minutes`/
  `rss_last_aggregation`. Lógica pura em `RssSchedule` (`isDue`,
  `nextSlotAfter`, `lastSlotAtOrBefore`), testada.
- `RssScheduler` (iniciado em `main.dart`) arma um `Timer` até o próximo
  horário e, ao abrir/retomar o app, recupera um horário perdido.
  **Limitação:** com o app fechado nada roda — agendamento pelo SO
  (Android WorkManager) exigiria dependência nova; pendente de aprovação.
- `RssAggregator` busca as fontes habilitadas, parse em isolate
  (`compute`, SPEC §11, ver [performance.md](performance.md)), grava em
  `rss_articles` e poda itens **não salvos** com mais de 7 dias. Falha
  isolada por fonte; só se todas falharem lança `RssAllFeedsFailed`.
  Execuções concorrentes (timer + pull-to-refresh) são deduplicadas.
- A UI lê só do store local (princípio de [architecture.md](architecture.md));
  pull-to-refresh dispara a agregação na hora.

### Leitura no app e "ler depois"

- Tap no item abre `RssArticleScreen` (`/stories/rss?id=<link>`).
  `extractArticleText` (regex, sem dependência de parser HTML) restringe a
  `<article>`/`<main>`/`<body>`, descarta script/nav/aside e coleta
  `p/h2/h3/li/blockquote`; abaixo de 3 parágrafos/500 caracteres retorna
  null e a tela mostra o resumo + "Abrir no navegador" (ex.: links do
  Google News, que redirecionam via JS).
- Texto extraído fica em `rss_articles.content` (disponível offline).
  Salvar (`saved = 1`) já baixa o conteúdo; salvos aparecem em Favoritos →
  filtro RSS e nunca são podados.

### Rede e privacidade

GET direto aos feeds e às páginas das matérias; User-Agent genérico sem
versão. Sem telemetria. Cores por categoria vêm de `AppCategoryColors`
([design_system.md](design_system.md)).

## Feeds do usuário e mídia (2026-12-09)

- `user_feeds` (schema v11, sincroniza): feeds de OPML/presets/URL entram
  numa das categorias fixas (`RssCategory`) escolhida pelo usuário e são
  agregados junto do catálogo estático. Presets: Reddit, Lobsters, Lemmy,
  Mastodon, YouTube (`videos.xml`), podcast.
- `rss_articles` ganhou `media_url/media_type/duration_seconds` (v12, podcast
  `<enclosure>`) e `shared` (v15, links do share target — só em Salvos).
- Itens duplicados entre fontes são colapsados na lista (ver
  [roadmap-aggregator.md](roadmap-aggregator.md)).

## Pendências

- Agendamento em segundo plano (WorkManager) — requer aprovar dependência.
- Resumo/priorização por LLM: ver [llm-summaries.md](llm-summaries.md).
- Sync de `rss_articles` via Nostr depende da Fase 4 ([sync.md](sync.md));
  ao entrar, avaliar sincronizar só os salvos (conteúdo pode ser grande).

## Fontes, filtros, capas e prioridade (2026-12-14, schema v17)

- **Fontes padrão** podem ser desativadas, removidas e restauradas
  (`app_preferences.rss_sources`, por URL). O que já está no store só é
  escondido (`hiddenSources`), não apagado.
- **Filtro de temas** aceita várias categorias (`rssFilterProvider`, só em
  memória). **Ver primeiro** (`app_preferences.rss_priority`): palavras-chave e
  categorias em ordem; em "Recentes" vale dentro de cada dia.
- **Ordenações**: sem notas da IA e sem ranking treinado (3 positivos e 3
  negativos), "Relevantes"/"Para você" ficam iguais a "Recentes" — a UI avisa.
- **Capas** (`rss_articles.image_url`): do feed (`media:*`, `enclosure`,
  `<img>`); senão `og:image` da matéria, em segundo plano após a agregação
  (até 40 por vez; `''` = procurada e não encontrada). Google News fica sem.
- **Fontes regionais** verificadas em 2026-12-14: G1 Petrolina, Carlos Britto,
  Waldiney Passos, Petrolina em Foco, Preto no Branco (RSS) e os canais
  PetrolinaNews, Divulga Petrolina, redeGN e Portal Spy (RSS público do
  YouTube). Canal por `@nome` é resolvido lendo o `channel_id` da página.
- **Instagram fica de fora**: não há RSS público e não implementamos coleta
  por scraping. LLM não resolve: o problema é acesso, não extração.
- **Navegador**: `openLink` usa o navegador interno (Custom Tabs/Safari View);
  em desktop/Web abre fora e explica o motivo, com detalhes técnicos.

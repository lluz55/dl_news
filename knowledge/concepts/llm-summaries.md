---
type: architecture-decision
---

# Resumo e priorização de notícias por LLM (planejamento)

> **Status: implementado (2026-12-09), opt-in e desligado por padrão.**
> Desvios em relação à proposta original:
> notas/resumos/briefings ficam no **banco local-only** ([local-index.md](local-index.md),
> `llm_notes`/`briefings`) e não em colunas de `rss_articles` — assim nunca
> sincronizam (decisão "não sincronizar na v1"); config (sem a chave) em
> `app_preferences` v13; chave em `flutter_secure_storage`. Ligar exige
> aceitar o aviso de privacidade. Código: `app/lib/domain/llm/`,
> `app/lib/data/remote/llm_client.dart`, telas `/settings/ai` e
> `/settings/digests`. Digest (#6) e ranking (#9) em
> [roadmap-aggregator.md](roadmap-aggregator.md).

## Objetivo

Após cada agregação ([rss-feeds.md](rss-feeds.md)), uma LLM acessível via
API **compatível com OpenAI** (`POST {baseUrl}/chat/completions`) gera:
1. um **briefing** da edição (manhã/noite) com as matérias mais relevantes;
2. uma **nota de relevância** (0–100) e um resumo de 1–2 frases por item,
   usados para ordenar a aba RSS ("Relevantes primeiro").

## Configuração (opt-in, desligado por padrão)

- Configurações → "Resumo por IA": `baseUrl`, `model`, chave de API,
  interesses do usuário (texto livre, ex. "IA, Petrolina, economia").
- Funciona com OpenAI, OpenRouter, Groq, Ollama/LM Studio locais etc.
- **Chave de API**: `flutter_secure_storage` (mesmo tratamento de segredo da
  chave Nostr, [security.md](security.md)) — nunca no SQLite sincronizado,
  nunca em log. `baseUrl`/`model`/interesses em `app_preferences`.

## Fluxo

1. `RssAggregator` termina → `LlmBriefingService.run(edition)` se habilitado.
2. Envia apenas título + resumo do feed + fonte + categoria dos itens novos
   (lotes de ~40, cortando por tokens) — **não** o texto completo, para
   custo e privacidade.
3. Prompt pede JSON estrito (`response_format: json_object`):
   `{"items":[{"id","score","summary"}],"briefing":"..."}`. Validação
   tolerante: id desconhecido é ignorado; JSON inválido → 1 retry, depois
   desiste silenciosamente (a aba continua funcionando sem IA).
4. Grava `rss_articles.llm_score`/`llm_summary` e nova tabela
   `rss_briefings (id, edition_at, text, model)`.
5. UI: card "Briefing da manhã/noite" no topo da aba RSS; ordenação
   "Relevantes"/"Recentes"; selo de score no tile; no leitor, botão
   "Resumir esta matéria" (sob demanda, envia o texto extraído).

## Arquitetura

- `data/remote/llm_client.dart`: cliente HTTP mínimo (`package:http`, já
  existente) — sem SDK novo. Timeout, sem streaming na v1.
- `domain/llm/`: `LlmSettings`, `LlmBriefingService`, montagem de prompt e
  parse em `compute` (SPEC §11).
- Schema v9: colunas `llm_score`, `llm_summary` + tabela `rss_briefings`.
- Testes: parse de respostas (válida, inválida, ids extras), montagem de
  lote, serviço com cliente fake.

## Decisões a alinhar antes de implementar

- **Tráfego de rede novo**: AGENTS.md/SPEC §10 restringem tráfego aos relays;
  feeds já abriram exceção. Um endpoint de LLM (possivelmente de terceiros)
  recebe títulos/interesses do usuário → precisa ser opt-in explícito com
  aviso de privacidade na tela; recomendar endpoint local (Ollama) como
  opção privada.
- Sync: score/resumo são derivados — não sincronizar (recalcular por
  dispositivo) ou sincronizar para economizar custo? Proposta: não
  sincronizar na v1.
- Custo: limite de itens por edição configurável.

## Fases

1. Settings + cliente + "Resumir esta matéria" sob demanda (menor risco).
2. Score + ordenação "Relevantes".
3. Briefing por edição + notificação local (depende do agendamento em
   segundo plano).

## Compatibilidade entre provedores (2026-12-14)

- O `detail` do erro do provedor aparece na UI (chave mascarada).
- HTTP 400: repete só com `model` + `messages` (sem `temperature` e
  `response_format`).
- Modelos Claude no Command Code só existem em `/messages` (formato
  Anthropic); o cliente roteia sozinho.
- "Escolher modelo do provedor" lista `GET {baseUrl}/models`.

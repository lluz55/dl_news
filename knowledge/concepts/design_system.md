---
type: architecture-decision
---

# Design system de componentes

## Decisão

O redesign de UI segue um **design system próprio, por categoria funcional**
(inspirado em Radix UI / Shadcn), construído **sobre Material 3 como base** —
componentes nativos M3 são usados direto quando servem; criamos componentes
próprios (`app/lib/ui/theme/components/`) só onde M3 não atende. Cada
componente tem **API declarativa** (props nomeadas estilo M3: `leading`,
`trailing`, `title`, `subtitle`), sem padrão de slots/`asChild`.

Categorias (7): `buttons`, `inputs`, `surfaces` (card/sheet/dialog),
`navigation`, `data-display` (list/tile), `feedback` (badge/snackbar),
`overlay` (modal/menu). Cada categoria tem um **componente-âncora** que
define o padrão (props declarativas, tokens de `AppSpacing`/`AppStatusColors`,
M3 como base):

| Categoria | Âncora | Arquivo |
|-----------|--------|---------|
| buttons | `AppRadioGroup<T>` (select) + `AppSwitch` (boolean) — **âncora única relaxada** | `components/app_radio_group.dart`, `components/app_switch.dart` |
| inputs | `AppTextField` | `components/app_text_field.dart` |
| surfaces | `AppCard` | `components/app_card.dart` |
| navigation | `AppSearchBar` | `components/app_search_bar.dart` |
| data-display | `AppListTile` | `components/app_list_tile.dart` |
| feedback | `AppBadge` | `components/app_badge.dart` |
| overlay | `showAppBottomSheet()` | `components/app_bottom_sheet.dart` |

O sistema de **cor** foi reformulado de "success/onSuccess só" para uma
**paleta algorítmica gerada em runtime**: a partir de cada seed color
(`AppTheme.seedPalette`, 18 cores) gera-se uma escala tonal **50-900 em
OKLCH** (espaço perceptual, algoritmo de Björn Ottosson, domínio público) —
ver `app/lib/ui/theme/color/seed_scale.dart`. A geração é **cacheada em
memória** (`Map<Color, SeedScale>`) para não recalcular em rebuilds de tema.
Em dark a curva de lightness é **invertida** (tom 50 vira o mais escuro).

**Redesign 2026-09 — cores por categoria:** além da paleta de seed, existe um
sistema de **cores por fonte/categoria** em `app/lib/ui/theme/app_category_colors.dart`
(`AppCategoryColors`, `ThemeExtension`): cada `FeedSource` (HN=laranja,
TabNews=verde, RSS=violeta) e cada `RssCategory` (Petrolina=âmbar,
Juazeiro=ciano, Tecnologia=azul, IA=fúcsia, Brasil=verde-claro) tem um
`CategoryColor` com `color`/`onColor`/`soft`/`onSoft` derivados de escalas
OKLCH — consumo via `context.categoryColors`. Aplicações: badges de score
(HN) e tabcoins (TabNews), chips de categoria RSS (tile + filtro), tabs da
`StoriesScreen` (ícone colorido), cards de onboarding (ícone+gradiente),
filtro de favoritos, barras de profundidade de comentários
(`depthColors`, 6 matizes OKLCH) e chip de tabcoins no detalhe do TabNews.
`StoryTile` aceita `rank` (1-based): top-3 vira medalha ouro/prata/bronze.

A paleta de seed foi expandida de 8 para 18 cores, adicionando: purple, cyan,
lime, fuchsia, orange, yellow, rose, sky, teal (duplicado como alias),
blueGrey — cobrindo espectro cromático mais amplamente para preferências
individuais de cor.

Integração com `AppTheme._build`: mantém o `ColorScheme` M3 (de
`ColorScheme.fromSeed` ou de `dynamic_color`) **intacto** e faz **override
seletivo** da primary family (`primary`, `onPrimary`, `primaryContainer`,
`onPrimaryContainer`) com a escala gerada — só quando há seed explícita
(fallback determinístico, sem dynamic_color). `AppStatusColors` ganhou
`warning`/`danger`/`info` (além de `success`), todos derivados de escalas
OKLCH semânticas fixas e com `on*` calculado por **máximo contraste WCAG AA**.
Nova adição: `neutral` (estados inativos, blueGrey), `urgent` (alertas
críticos, red tone 800 — mais escuro que danger), `note` (informação suave,
blue tone 500 — mais claro que info).

O `colorful` do pub.dev foi descartado: é pacote Dart 1 / 10 anos,
incompatível com o SDK >=3.4. OKLCH é implementado em Dart puro (zero deps).

Primeiro componente entregue: `AppSegmentedButton<T>` (wrapper tipado do
`SegmentedButton` M3) — substituiu `TabBar` (HN/TabNews) e toggles de 2
estados por seleção única consistente. **Revisado (grilling 2026-07-16):**
`AppSegmentedButton<T>` é substituído por `AppToggleGroup<T>` (pill group
estilo Shadcn), que posteriormente foi substituído por `AppRadioGroup<T>` —
grupo vertical de `RadioListTile`s baseando-se nos tokens de `AppSpacing`/`AppStatusColors`.
Essa mudança foi decidida para garantir acessibilidade e clareza visual completa
em diálogos de configurações, telas de onboarding e filtros na barra de favoritos.

Decisões de domínio que surgiram do grilling (ver `log.md` 2026-07-16):

- **`AppRadioGroup<T>` é só select, não tem modo `nav`.** O `StoriesScreen`
  usava o antigo segmented como "tabs", mas são só 2 opções do mesmo enum `FeedSource`
  (não navegação entre views). `StoriesScreen` **volta a ser um `TabBar`
  real** (categoria `navigation`), ligado ao mesmo estado `feedSource`
  compartilhado com o controle de settings. A decisão anterior de "segmented
  substitui TabBar" foi revertida.
- **Seleção binária entre opções nomeadas NÃO é `AppSwitch`.** `FeedSource` e
  `_FavFilter` (HN vs TabNews) são `enum` de 2 opções nomeadas → continuam no
  `AppRadioGroup<T>` com 2 ou mais itens. `AppSwitch` é reservado para **boolean
  on/off de verdade** (estado verdadeiro/falso), que existe em outras telas.
- **Regra de âncora única relaxada.** A categoria `buttons` não tem um
  pattern-setter obrigatório: `AppRadioGroup<T>` (selectors) e `AppSwitch`
  (boolean) coexistem. O padrão declarativo (`leading`/`trailing`/`title`/
  `subtitle`, tokens de tema) continua valendo para ambos e pros demais 6
  componentes.

## Por quê

- **Por categoria, não atômico estrito**: granularidade suficiente para
  reuso sem a cerimônia de atomic-design em um app de ~19 telas.
- **M3 como base + override seletivo**: aproveita o theming nativo (e o
  Material You quando o SO expõe) sem reinventar contraste/estados de
  componente; a escala OKLCH só cobre o que falta (tons de marca
  consistentes e previsíveis entre light/dark).
- **OKLCH em runtime**: tons equidistantes na percepção, sem os "degraus"
  de HSV/HSL; cache evita custo em rebuilds.
- **on* por máximo contraste**: tints claros em dark (luminância ~0.45)
  ficam numa faixa ambígua para o limiar 0.5 — escolher preto/branco pelo
  contraste efetivo garante AA em ambos os brilhos.

## Erros comuns de agente

- Usar `Color.red`/`Color.green` (getter `int` depreciado no Flutter 3.44):
  use `color.r`/`color.g`/`color.b` (0..1) ou `color.a` (0..1, não 0..255).
- `dart:math` **não** tem `cbrt`: use `math.pow(x, 1/3)`.
- Ao converter linear→sRGB para um `Color`, multiplique por 255 **antes**
  de arredondar (`(v.clamp(0,1)*255).round()`), senão 0.95 vira `1` decimal
  e a cor colapsa para quase-preto.
- Não introduzir dependência de cor externa: o OKLCH é deliberadamente
  self-contained (projeto offline-first, flake pinado).

## Onde isso vive no código

- `app/lib/ui/theme/color/seed_scale.dart` — OKLCH, `SeedScale`,
  `cachedSeedScale`, `onColor`.
- `app/lib/ui/theme/app_status_colors.dart` — `AppStatusColors`
  (success/warning/danger/info/neutral/urgent/note).
- `app/lib/ui/theme/app_category_colors.dart` — `AppCategoryColors`
  (cores por `FeedSource`/`RssCategory`, `depthColors`), `CategoryColor`,
  `context.categoryColors`.
- `app/lib/ui/theme/app_theme.dart` — `AppTheme._build` (override
  seletivo da primary family), `AppTheme.highContrast` (tema WCAG AAA),
  `AppTheme.seedPalette` (18 cores), tipografia Sora/Inter.
- `app/lib/ui/theme/components/` — componentes do design system. `buttons`:
  `app_radio_group.dart` (`AppRadioGroup<T>`, ex-`app_toggle_group`;
  `AppRadioOption.color` p/ ícone colorido),
  `app_switch.dart` (`AppSwitch`, boolean). Demais âncoras: `app_text_field`,
  `app_card`, `app_search_bar`, `app_list_tile`, `app_badge`,
  `app_bottom_sheet`. `StoriesScreen` usa `TabBar` M3 (categoria
  `navigation`), não mais o pill group.
- Testes: `app/test/ui/theme/seed_scale_test.dart` (WCAG AA, monotonicidade
  de lightness, cache); `app/test/ui/theme/app_category_colors_test.dart`
  (distinção de cores, contraste AA de `onColor`/`onSoft`, `depthColors`);
  `app/test/ui/theme/components_test.dart` (`AppRadioGroup`, `AppSwitch`).

## Visualização em cards (2026-12-14, schema v18)

- Preferência `FeedViewMode { list, cards }` em `FeedSourceSettings`
  (`app_preferences.feed_view_mode`, padrão `list`, sincronizada via CRDT).
  Alternância pelo ícone na AppBar de `StoriesScreen` (todas as abas
  HN/TabNews/RSS) e por `AppRadioGroup` em Configurações → Aparência.
- Modo **cards — variação B "card compacto enriquecido"**: mantém a densidade
  e o layout dos tiles atuais, mas mostra resumo de **3 linhas** (2 no modo
  lista), miniatura maior à direita no RSS (112×84 quando há capa; sem capa o
  texto ocupa a largura toda) e rodapé de meta/ação consistente. `StoryTile`,
  `TabNewsPostTile` e `RssItemTile` aceitam `viewMode` com default `list`
  (Favoritos continua em lista).
- **Somente dados locais, sem rede extra na lista**: trecho RSS vem de
  `summary` (fallback `content`), TabNews de `body` via `stripMarkdown`, HN de
  `text` (Ask HN) via `stripHtml`; sem resumo local fica título + URL/domínio
  + meta. Capas RSS continuam `imageUrl` já agregado.
- Testes: `app/test/data/local/feed_source_local_repository_test.dart` e
  `app/test/ui/feed_view_mode_test.dart` (breakpoints/light-dark/locales).

Relacionado: [theming.md](theming.md) (tokens base, Material You),
[ui-adaptive.md](ui-adaptive.md) (breakpoints/navegação),
[rss-feeds.md](rss-feeds.md) (capas e resumos RSS),
[testing.md](testing.md).

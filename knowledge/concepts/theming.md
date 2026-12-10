---
type: architecture-decision
---

# Sistema de temas (design tokens)

## Decisão

Existe um sistema de temas único em `app/lib/ui/theme/` — cor, tipografia e
espaçamento nunca são hardcoded em widgets. Base: `ColorScheme.fromSeed`
(Material 3) com a variante **M3 Expressive**
(`dynamicSchemeVariant: DynamicSchemeVariant.expressive`), tanto no fallback
por seed color quanto no Material You (`dynamic_color`/`DynamicColorBuilder`,
quando o SO expõe paleta dinâmica). `AppTheme` também define temas de
componente (cards, botões, campos, navegação, FAB) com cantos mais
arredondados/expressivos. Tokens de espaçamento/raio vivem num
`ThemeExtension` próprio (`AppSpacing`, incluindo `radiusLarge` para
superfícies grandes), acessível via `context.spacing`; cor semântica de
sucesso (sem papel nativo no `ColorScheme` M3) vive em outro
`ThemeExtension`, `AppStatusColors` (`context.statusColors`). Light e dark
são sempre implementados em paralelo — nunca uma feature só com um dos dois.

Modo de tema (claro/escuro/sistema), seed color (paleta curada,
`AppTheme.seedPalette` — 18 cores), uso de cor dinâmica e modo high-contrast
(WCAG AAA) são **configuráveis pelo usuário** (seção "Aparência" em
`SettingsScreen`) — persistidos via `ThemeSettingsRepository`/
`ThemeSettingsLocalRepository` na tabela `app_preferences` do `AppDatabase`
(linha única, mesmo padrão CRDT do resto do domínio; `seed_color` nulo = usa
`AppTheme.defaultSeedColor`).

**Tipografia (redesign 2026-09):** Sora (display/títulos) + Inter (corpo) via
`google_fonts`, com os TTFs embutidos em `assets/fonts/` e
`GoogleFonts.config.allowRuntimeFetching = false` em `main.dart` — o app é
offline-first e não faz tráfego de rede fora dos relays (SPEC §10). O
`AppTheme._build` mescla os dois temas do google_fonts sobre a base M3
(tamanhos/cores preservados), com letter-spacing negativo nos títulos.
Testes que constroem `AppTheme` precisam de
`TestWidgetsFlutterBinding.ensureInitialized()` (o google_fonts carrega as
fontes do asset bundle em runtime).

## Por quê

Tratado como sistema desde o início (não retrofit) porque cor/spacing
soltos pelo código são o tipo de dívida técnica que se espalha rápido e
fica cara de consolidar depois — cada widget vira um lugar a mais para
caçar quando o tema muda. Tema configurável (não só Material You automático)
porque nem toda plataforma expõe cor dinâmica e nem todo usuário quer a cor
do papel de parede do SO.

## Erros comuns de agente

- Comparar `Color`s de seed (`Colors.indigo` etc.) direto com `==`: uma
  `MaterialColor` da paleta nunca é `==` a um `Color` puro reconstruído do
  banco (`ColorScheme.fromSeed`/persistência trabalham com o ARGB puro).
  Sempre comparar por `.toARGB32()` (ver `_SeedColorSwatch` em
  `settings_screen.dart` e os testes de `theme_settings_local_repository_test.dart`).
- Adicionar uma migração de schema (`app_preferences`, `vault_lock_settings`)
  sem `onUpgrade`: bases já existentes ficam sem a tabela nova. Ver
  `AppDatabase._onUpgrade`/`HiddenDatabase._onUpgrade` e o `onUpgrade` que
  `CipheredSqliteCrdt.open` precisou ganhar para isso ser possível fora da Web.

## Onde isso vive no código

`app/lib/ui/theme/app_theme.dart` (`AppTheme.light/dark`, paleta, temas de
componente, `AppTheme.highContrast`, `AppTheme.trueDark`),
`app/lib/ui/theme/app_spacing.dart` (`AppSpacing`, `context.spacing`),
`app/lib/ui/theme/app_status_colors.dart` (`AppStatusColors`,
`context.statusColors`), wiring de Material You + preferências em
`app/lib/main.dart` (`DynamicColorBuilder` + `themeSettingsProvider`).
Persistência: `app/lib/domain/theme_settings.dart`,
`app/lib/data/local/theme_settings_local_repository.dart`. UI de escolha:
seção "Aparência" em `app/lib/ui/screens/settings_screen.dart`.

Relacionado: [ui-adaptive.md](ui-adaptive.md), [i18n.md](i18n.md) (mesma
lógica de "nunca hardcode, sempre token/recurso central" aplicada a texto),
[security.md](security.md) (mesmo padrão de settings CRDT aplicado aos
timeouts do modo seguro, mas cifrado dentro do baú em vez do `AppDatabase`
do disfarce).

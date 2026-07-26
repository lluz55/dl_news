---
type: architecture-decision
---

# UI adaptativa: mobile, tablet e desktop

## Decisão

A experiência deve ser boa em **celular, tablet e desktop** — não apenas
"não quebrar". Cada breakpoint Material 3 é um alvo de UX de primeira
classe:

| Faixa | Largura | Dispositivo típico | Navegação |
|-------|---------|---------------------|-----------|
| Compact | < 600dp | Celular | `NavigationBar` |
| Medium | 600–840dp | Tablet retrato / janela pequena de desktop | `NavigationRail` |
| Expanded | > 840dp | Tablet paisagem / desktop | `NavigationDrawer` |

Uma shell de navegação única (`go_router` `ShellRoute`) decide o componente
via `MediaQuery`/`LayoutBuilder`, preservando estado das abas.

Adicionalmente, nas telas maiores (breakpoints `medium` e `expanded` / `>= 600dp`):
- **Barra lateral colapsável/expansível:** Alterna dinamicamente entre `NavigationDrawer` (expandida - largura 280dp) e `NavigationRail` (colapsada - com ícones e botão de expansão no topo), de acordo com o estado do `sidebarExpandedProvider`.
- **Modais adaptativos:** Os helpers `showSettingsSheet` e `showAppBottomSheet` alternam dinamicamente entre um `Dialog` Material 3 centralizado com botão de fechamento (se a tela for `>= 600dp`) ou um `showModalBottomSheet` nativo (se a tela for `< 600dp`).

Alvos de toque ≥ 48×48dp em compact/medium; em expanded/desktop, suporte a
mouse/teclado (hover, foco visível, atalhos, scroll). Nenhuma
funcionalidade exclusiva de um form factor.

## Por quê

O template visa três plataformas de primeira classe (Android, Linux, Web) —
cada uma coexiste com múltiplos form factors reais (celular Android, tablet
Android, janela Linux redimensionável, browser em qualquer largura). Tratar
um breakpoint como "principal" e os outros como fallback degrada a UX nas
plataformas não-priorizadas.

## Onde isso vive no código

`app/lib/ui/nav/` (shell adaptativa, `sidebarExpandedProvider` e `AdaptiveScaffold`), `app/lib/ui/theme/components/app_bottom_sheet.dart` e `app/lib/ui/screens/settings/settings_sheet.dart` (modais adaptativos). Testado com widget tests nos três breakpoints (ver `app/test/widget/`).

Relacionado: [architecture.md](architecture.md).


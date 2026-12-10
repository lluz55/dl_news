import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_category_colors.dart';
import 'app_spacing.dart';
import 'app_status_colors.dart';
import 'color/seed_scale.dart';

/// Sistema de temas único (SPEC §9.1): cores, tipografia e espaçamento nunca
/// são hardcoded em widgets — tudo vem daqui. Toda tela/feature nova
/// consome estes tokens (ou propõe uma extensão neles), nunca um valor
/// solto. Cobre Material You (`dynamicScheme`, ver `main.dart`/
/// `DynamicColorBuilder`) com fallback determinístico por seed color —
/// tanto o fallback quanto o dynamic scheme usam a variante M3 Expressive
/// (`DynamicSchemeVariant.expressive`), mais vívida/tonal que a variante
/// `tonalSpot` padrão. Light e dark são sempre implementados em paralelo.
class AppTheme {
  const AppTheme._();

  static const defaultSeedColor = Colors.teal;
  static const _spacing = AppSpacing();

  /// Paleta curada de seed colors (SettingsScreen, seção "Aparência") —
  /// cores testadas para gerar boas tonal palettes M3 nos dois brilhos.
  /// Expandida com tons adicionais para cobertura cromática mais ampla
  /// (ver knowledge/concepts/design_system.md).
  static const seedPalette = <Color>[
    defaultSeedColor,
    Colors.deepPurple,
    Colors.indigo,
    Colors.blue,
    Colors.green,
    Colors.amber,
    Colors.pink,
    Colors.red,
    Colors.purple,
    Colors.cyan,
    Colors.lime,
    Color(0xFFD946EF),
    Colors.orange,
    Colors.yellow,
    Color(0xFFF43F96),
    Color(0xFF0EA5E9),
    Colors.teal,
    Colors.blueGrey,
  ];

  static ThemeData light({ColorScheme? dynamicScheme, Color? seedColor}) {
    // "Sempre OKLCH": a primary family vem da escala gerada em runtime
    // independente de dynamic color — ignora a cor do SO (decisão do redesign,
    // ver knowledge/concepts/design_system.md). O resto do ColorScheme (surface,
    // secondary, tertiary, error) ainda vem de dynamic_color ou do fallback.
    final effectiveSeed = seedColor ?? defaultSeedColor;
    return _build(
      dynamicScheme ??
          ColorScheme.fromSeed(
            seedColor: effectiveSeed,
            brightness: Brightness.light,
            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
          ),
      seedColor: effectiveSeed,
    );
  }

  static ThemeData dark({ColorScheme? dynamicScheme, Color? seedColor}) {
    final effectiveSeed = seedColor ?? defaultSeedColor;
    return _build(
      dynamicScheme ??
          ColorScheme.fromSeed(
            seedColor: effectiveSeed,
            brightness: Brightness.dark,
            dynamicSchemeVariant: DynamicSchemeVariant.expressive,
          ),
      seedColor: effectiveSeed,
    );
  }

  /// OLED-optimized dark theme with pure black background (#000). All
  /// surface colors are collapsed to true black, saving battery on
  /// OLED/AMOLED screens while keeping M3 semantics for components.
  static ThemeData trueDark({ColorScheme? dynamicScheme, Color? seedColor}) {
    final base = dark(dynamicScheme: dynamicScheme, seedColor: seedColor);
    const trueBlack = Color(0xFF000000);
    return base.copyWith(
      scaffoldBackgroundColor: trueBlack,
      colorScheme: base.colorScheme.copyWith(
        surface: trueBlack,
        surfaceContainerLowest: trueBlack,
        surfaceContainerLow: const Color(0xFF0A0A0A),
        surfaceContainer: const Color(0xFF121212),
        surfaceContainerHigh: const Color(0xFF1A1A1A),
        surfaceContainerHighest: const Color(0xFF222222),
        surfaceTint: trueBlack,
      ),
      cardTheme: base.cardTheme.copyWith(
        color: const Color(0xFF121212),
      ),
      navigationBarTheme: base.navigationBarTheme.copyWith(
        backgroundColor: trueBlack,
      ),
      bottomAppBarTheme: base.bottomAppBarTheme.copyWith(
        color: trueBlack,
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: const Color(0xFF1A1A1A),
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: const Color(0xFF121212),
      ),
    );
  }

  /// High-contrast theme variant for accessibility (WCAG AAA target).
  /// Boosts surface-to-on contrast, increases minimum font weight, and
  /// widens borders. Derived from the dark or light base and overrides
  /// selective tokens — not a full rebuild.
  static ThemeData highContrast({
    ColorScheme? dynamicScheme,
    Color? seedColor,
    bool dark = true,
  }) {
    final base = dark
        ? AppTheme.dark(dynamicScheme: dynamicScheme, seedColor: seedColor)
        : AppTheme.light(dynamicScheme: dynamicScheme, seedColor: seedColor);
    final scheme = base.colorScheme;
    return base.copyWith(
      colorScheme: scheme.copyWith(
        primary: scheme.primary.withValues(
          red: (scheme.primary.r * 1.15).clamp(0, 1),
          green: (scheme.primary.g * 1.15).clamp(0, 1),
          blue: (scheme.primary.b * 1.15).clamp(0, 1),
        ),
        onPrimary:
            scheme.brightness == Brightness.dark ? Colors.white : Colors.black,
        onSurface:
            scheme.brightness == Brightness.dark ? Colors.white : Colors.black,
        onSurfaceVariant: scheme.brightness == Brightness.dark
            ? const Color(0xFFE0E0E0)
            : const Color(0xFF202020),
        outline: scheme.brightness == Brightness.dark
            ? const Color(0xFFCCCCCC)
            : const Color(0xFF333333),
        outlineVariant: scheme.brightness == Brightness.dark
            ? const Color(0xFF444444)
            : const Color(0xFFCCCCCC),
      ),
      textTheme: base.textTheme.copyWith(
        bodyLarge: base.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
        bodySmall: base.textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.3,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.3,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.3,
        ),
        headlineLarge: base.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
      ),
      cardTheme: base.cardTheme.copyWith(
        elevation: 0,
        color: scheme.brightness == Brightness.dark
            ? const Color(0xFF0A0A0A)
            : scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_spacing.radiusLarge),
          side: BorderSide(
            color: scheme.brightness == Brightness.dark
                ? const Color(0xFFCCCCCC)
                : const Color(0xFF333333),
            width: 2,
          ),
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: scheme.brightness == Brightness.dark
            ? const Color(0xFF121212)
            : scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: scheme.brightness == Brightness.dark
                ? const Color(0xFFCCCCCC)
                : const Color(0xFF333333),
            width: 2,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: scheme.primary,
            width: 3,
          ),
        ),
      ),
      switchTheme: base.switchTheme.copyWith(
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        trackOutlineWidth: WidgetStateProperty.all(0),
      ),
      checkboxTheme: base.checkboxTheme.copyWith(
        side: BorderSide(
          color: scheme.brightness == Brightness.dark
              ? const Color(0xFFCCCCCC)
              : const Color(0xFF333333),
          width: 2.5,
        ),
      ),
      radioTheme: base.radioTheme.copyWith(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return scheme.brightness == Brightness.dark
              ? const Color(0xFFCCCCCC)
              : const Color(0xFF333333);
        }),
      ),
    );
  }

  static ThemeData _build(ColorScheme baseScheme, {Color? seedColor}) {
    // "Sempre OKLCH": a primary family (primary/onPrimary/primaryContainer/
    // onPrimaryContainer) vem da escala OKLCH 50-900 gerada em runtime a partir
    // da seed, ignorando a cor de marca do dynamic_color. O resto do
    // ColorScheme (surface/secondary/tertiary/error) permanece do M3/dynamic.
    var scheme = baseScheme;
    if (seedColor != null) {
      final dark = scheme.brightness == Brightness.dark;
      final scale = cachedSeedScale(seedColor, dark: dark);
      scheme = scheme.copyWith(
        primary: scale[500],
        onPrimary: onColor(scale[500]),
        primaryContainer: dark ? scale[800] : scale[100],
        onPrimaryContainer: dark ? scale[100] : scale[900],
      );
    }

    final radius = BorderRadius.circular(_spacing.radius);
    final radiusLarge = BorderRadius.circular(_spacing.radiusLarge);

    final typography = Typography.material2021();
    final baseTextTheme = scheme.brightness == Brightness.light
        ? typography.black
        : typography.white;
    // Tipografia do redesign 2026-09: Sora (display geométrico) para
    // títulos/headlines, Inter (legível) para corpo/rótulos. As fontes vêm
    // de assets/fonts/ (offline-first; `allowRuntimeFetching = false` em
    // main.dart). Tamanhos/cores continuam os do M3 — só a família muda.
    final soraTheme = GoogleFonts.soraTextTheme(baseTextTheme);
    final interTheme = GoogleFonts.interTextTheme(baseTextTheme);
    final textTheme = interTheme.copyWith(
      displayLarge: soraTheme.displayLarge?.copyWith(letterSpacing: -1.5),
      displayMedium: soraTheme.displayMedium?.copyWith(letterSpacing: -1),
      displaySmall: soraTheme.displaySmall?.copyWith(letterSpacing: -0.5),
      headlineLarge: soraTheme.headlineLarge?.copyWith(letterSpacing: -1),
      headlineMedium: soraTheme.headlineMedium?.copyWith(letterSpacing: -0.5),
      headlineSmall: soraTheme.headlineSmall?.copyWith(letterSpacing: -0.25),
      titleLarge: soraTheme.titleLarge?.copyWith(letterSpacing: -0.25),
      titleMedium: soraTheme.titleMedium?.copyWith(letterSpacing: -0.25),
      titleSmall: soraTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: textTheme,
      extensions: [
        _spacing,
        scheme.brightness == Brightness.dark
            ? AppStatusColors.dark
            : AppStatusColors.light,
        scheme.brightness == Brightness.dark
            ? AppCategoryColors.dark
            : AppCategoryColors.light,
      ],
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      switchTheme: SwitchThemeData(
        // Estilo flat sem ícone no thumb e sem borda no track — trilha
        // sólida (cor de marca quando ligado, neutra quando desligado) com
        // thumb sempre de alto contraste, no padrão de toggles atuais
        // (Stripe/Linear/Notion) em vez do M3 "clássico" com check/x.
        splashRadius: 20,
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withAlpha(97);
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return scheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withAlpha(31);
          }
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        trackOutlineWidth: WidgetStateProperty.all(0),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            if (states.contains(WidgetState.pressed)) {
              return scheme.primary.withAlpha(40);
            }
            if (states.contains(WidgetState.hovered)) {
              return scheme.primary.withAlpha(12);
            }
            return scheme.primary.withAlpha(8);
          }
          if (states.contains(WidgetState.pressed)) {
            return scheme.onSurface.withAlpha(40);
          }
          if (states.contains(WidgetState.hovered)) {
            return scheme.onSurface.withAlpha(12);
          }
          return scheme.onSurface.withAlpha(8);
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return scheme.onSurfaceVariant;
        }),
        side: BorderSide(color: scheme.outline, width: 1.5),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            if (states.contains(WidgetState.pressed)) {
              return scheme.primary.withAlpha(40);
            }
            if (states.contains(WidgetState.hovered)) {
              return scheme.primary.withAlpha(12);
            }
            return scheme.primary.withAlpha(8);
          }
          if (states.contains(WidgetState.pressed)) {
            return scheme.onSurface.withAlpha(40);
          }
          if (states.contains(WidgetState.hovered)) {
            return scheme.onSurface.withAlpha(12);
          }
          return scheme.onSurface.withAlpha(8);
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primary;
          }
          return scheme.onSurfaceVariant;
        }),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            if (states.contains(WidgetState.pressed)) {
              return scheme.primary.withAlpha(40);
            }
            if (states.contains(WidgetState.hovered)) {
              return scheme.primary.withAlpha(12);
            }
            return scheme.primary.withAlpha(8);
          }
          if (states.contains(WidgetState.pressed)) {
            return scheme.onSurface.withAlpha(40);
          }
          if (states.contains(WidgetState.hovered)) {
            return scheme.onSurface.withAlpha(12);
          }
          return scheme.onSurface.withAlpha(8);
        }),
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: radiusLarge),
        margin: EdgeInsets.zero,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide.none,
        backgroundColor: scheme.surfaceContainerHighest,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: radiusLarge),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(_spacing.radiusLarge),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: EdgeInsets.symmetric(
            horizontal: _spacing.lg,
            vertical: _spacing.md,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: EdgeInsets.symmetric(
            horizontal: _spacing.lg,
            vertical: _spacing.md,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(borderRadius: radiusLarge),
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorShape: RoundedRectangleBorder(borderRadius: radius),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorShape: RoundedRectangleBorder(borderRadius: radius),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        indicatorShape: RoundedRectangleBorder(borderRadius: radius),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: radius),
        contentPadding: EdgeInsets.symmetric(horizontal: _spacing.md),
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: textTheme.bodyLarge,
        subtitleTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../domain/feed_source_settings.dart';
import '../../domain/rss/rss_category.dart';
import 'color/seed_scale.dart';

/// Cor de uma categoria/fonte com par de contraste calculado (WCAG, via
/// [onColor] de `color/seed_scale.dart`) — nunca hardcodar cor num widget.
@immutable
class CategoryColor {
  const CategoryColor({
    required this.color,
    required this.onColor,
    required this.soft,
    required this.onSoft,
  });

  /// Cor saturada da categoria (tom 500–600) — badges, indicadores.
  final Color color;

  /// Texto/ícone sobre [color] — máximo contraste.
  final Color onColor;

  /// Tint suave (tom 100 light / 800 dark) — fundos de chip/seletor.
  final Color soft;

  /// Texto/ícone sobre [soft] — tom 800 light / 200 dark.
  final Color onSoft;
}

/// Sistema de cores por categoria/fonte de notícias (redesign 2026-09):
/// cada fonte ([FeedSource]) e cada categoria RSS ([RssCategory]) tem uma
/// cor própria derivada de escalas OKLCH 50-900 (perceptuais, consistentes
/// entre light/dark). Consumo via `context.categoryColors` — nunca
/// hardcodar cor num widget (SPEC §9.1). Ver
/// knowledge/concepts/design_system.md.
@immutable
class AppCategoryColors extends ThemeExtension<AppCategoryColors> {
  const AppCategoryColors({
    required this.hn,
    required this.tabnews,
    required this.rss,
    required this.petrolina,
    required this.juazeiro,
    required this.tecnologia,
    required this.inteligenciaArtificial,
    required this.brasil,
    required this.depthColors,
  });

  final CategoryColor hn;
  final CategoryColor tabnews;
  final CategoryColor rss;
  final CategoryColor petrolina;
  final CategoryColor juazeiro;
  final CategoryColor tecnologia;
  final CategoryColor inteligenciaArtificial;
  final CategoryColor brasil;

  /// Paleta vibrante para as barras de profundidade de comentários
  /// (tela de detalhe) — matizes equidistantes em OKLCH.
  final List<Color> depthColors;

  CategoryColor feed(FeedSource source) => switch (source) {
        FeedSource.hn => hn,
        FeedSource.tabnews => tabnews,
        FeedSource.rss => rss,
      };

  CategoryColor rssCategory(RssCategory category) => switch (category) {
        RssCategory.petrolina => petrolina,
        RssCategory.juazeiro => juazeiro,
        RssCategory.tecnologia => tecnologia,
        RssCategory.inteligenciaArtificial => inteligenciaArtificial,
        RssCategory.brasil => brasil,
      };

  static AppCategoryColors _build(bool dark) {
    CategoryColor make(Color seed, int tone) {
      final scale = cachedSeedScale(seed, dark: dark);
      return CategoryColor(
        color: scale[tone],
        onColor: onColor(scale[tone]),
        soft: dark ? scale[800] : scale[100],
        onSoft: dark ? scale[200] : scale[800],
      );
    }

    return AppCategoryColors(
      hn: make(Colors.orange, 600),
      tabnews: make(Colors.green, 600),
      rss: make(Colors.deepPurple, 500),
      petrolina: make(Colors.amber, 600),
      juazeiro: make(Colors.cyan, 600),
      tecnologia: make(Colors.blue, 600),
      inteligenciaArtificial: make(const Color(0xFFD946EF), 500),
      brasil: make(Colors.lightGreen, 600),
      depthColors: [
        oklchToColor(0.62, 0.16, 25),
        oklchToColor(0.62, 0.16, 205),
        oklchToColor(0.62, 0.16, 145),
        oklchToColor(0.62, 0.16, 280),
        oklchToColor(0.62, 0.16, 330),
        oklchToColor(0.62, 0.16, 80),
      ],
    );
  }

  static final light = _build(false);
  static final dark = _build(true);

  @override
  AppCategoryColors copyWith({
    CategoryColor? hn,
    CategoryColor? tabnews,
    CategoryColor? rss,
    CategoryColor? petrolina,
    CategoryColor? juazeiro,
    CategoryColor? tecnologia,
    CategoryColor? inteligenciaArtificial,
    CategoryColor? brasil,
    List<Color>? depthColors,
  }) =>
      AppCategoryColors(
        hn: hn ?? this.hn,
        tabnews: tabnews ?? this.tabnews,
        rss: rss ?? this.rss,
        petrolina: petrolina ?? this.petrolina,
        juazeiro: juazeiro ?? this.juazeiro,
        tecnologia: tecnologia ?? this.tecnologia,
        inteligenciaArtificial:
            inteligenciaArtificial ?? this.inteligenciaArtificial,
        brasil: brasil ?? this.brasil,
        depthColors: depthColors ?? this.depthColors,
      );

  @override
  AppCategoryColors lerp(ThemeExtension<AppCategoryColors>? other, double t) {
    if (other is! AppCategoryColors) return this;
    CategoryColor lerpColor(CategoryColor a, CategoryColor b) => CategoryColor(
          color: Color.lerp(a.color, b.color, t)!,
          onColor: Color.lerp(a.onColor, b.onColor, t)!,
          soft: Color.lerp(a.soft, b.soft, t)!,
          onSoft: Color.lerp(a.onSoft, b.onSoft, t)!,
        );
    return AppCategoryColors(
      hn: lerpColor(hn, other.hn),
      tabnews: lerpColor(tabnews, other.tabnews),
      rss: lerpColor(rss, other.rss),
      petrolina: lerpColor(petrolina, other.petrolina),
      juazeiro: lerpColor(juazeiro, other.juazeiro),
      tecnologia: lerpColor(tecnologia, other.tecnologia),
      inteligenciaArtificial:
          lerpColor(inteligenciaArtificial, other.inteligenciaArtificial),
      brasil: lerpColor(brasil, other.brasil),
      depthColors: [
        for (var i = 0; i < depthColors.length; i++)
          Color.lerp(depthColors[i], other.depthColors[i], t)!,
      ],
    );
  }
}

extension AppCategoryColorsContext on BuildContext {
  AppCategoryColors get categoryColors =>
      Theme.of(this).extension<AppCategoryColors>() ?? AppCategoryColors.light;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Geração de escalas tonais 50-900 perceptuais a partir de uma seed color,
/// em runtime, com cache em memória. Usa OKLab/OKLCH (algoritmo de Björn
/// Ottosson, domínio público) — espaço perceptual onde a lightness é
/// uniforme, evitando as distorções de HSV/HSL. Substitui dependência de lib
/// externa (o `colorful` do pub.dev é Dart 1 / 10 anos, incompatível com o
/// SDK >=3.4). Ver knowledge/concepts/design_system.md.
///
/// O app já tem `ColorScheme.fromSeed` (M3) como base do `ColorScheme`; a
/// `SeedScale` sobrescreve seletivamente os tons de marca (primary family)
/// quando a seed é explícita (fallback determinístico, sem dynamic_color).

const List<int> _tones = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900];

/// Lightness-alvo (0..1) por tom. Em light, 50 é o mais claro; em dark a
/// curva é invertida (50 vira o mais escuro) — "escala invertida" do plano.
const List<double> _lightLightness = [
  0.96,
  0.90,
  0.80,
  0.70,
  0.62,
  0.54,
  0.46,
  0.38,
  0.30,
  0.22,
];
const List<double> _darkLightness = [
  0.22,
  0.30,
  0.38,
  0.46,
  0.54,
  0.62,
  0.70,
  0.78,
  0.85,
  0.92,
];

/// Fator de chroma por tom (0..1) relativo à chroma da seed — tons extremos
/// ganham menos saturação para não estourar o gamut sRGB.
const List<double> _chromaFactor = [
  0.35,
  0.50,
  0.70,
  0.85,
  0.95,
  1.0,
  0.95,
  0.85,
  0.70,
  0.55,
];

double _srgbToLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _linearToSrgb(double c) => c <= 0.0031308
    ? c * 12.92
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

(double, double, double) _linearRgbToOklab(double r, double g, double b) {
  final l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b;
  final m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b;
  final s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b;
  final l_ = math.pow(l, 1 / 3).toDouble();
  final m_ = math.pow(m, 1 / 3).toDouble();
  final s_ = math.pow(s, 1 / 3).toDouble();
  final L = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_;
  final A = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_;
  final B = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_;
  return (L, A, B);
}

(double, double, double) _oklabToOklch(double L, double A, double B) {
  final C = math.sqrt(A * A + B * B);
  var H = math.atan2(B, A) * 180 / math.pi;
  if (H < 0) H += 360;
  return (L, C, H);
}

(double, double, double) _oklchToOklab(double L, double C, double H) {
  final rad = H * math.pi / 180;
  return (L, C * math.cos(rad), C * math.sin(rad));
}

(double, double, double) _oklabToLinearRgb(double L, double A, double B) {
  final l_ = L + 0.3963377774 * A + 0.2158037573 * B;
  final m_ = L - 0.1055613458 * A - 0.0638541728 * B;
  final s_ = L - 0.0894841775 * A - 1.2914855480 * B;
  final l = l_ * l_ * l_;
  final m = m_ * m_ * m_;
  final s = s_ * s_ * s_;
  final r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s;
  final g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s;
  final b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;
  return (r, g, b);
}

int _clamp255(double v) => (v.clamp(0.0, 1.0) * 255).round().clamp(0, 255);

Color _toColor(double r, double g, double b) => Color.fromARGB(
      255,
      _clamp255(_linearToSrgb(r)),
      _clamp255(_linearToSrgb(g)),
      _clamp255(_linearToSrgb(b)),
    );

/// Converte OKLCH em `Color`, reduzindo a chroma iterativamente até caber no
/// gamut sRGB (C=0 sempre é cinza válido, então converge).
Color oklchToColor(double L, double C, double H) {
  var c = C;
  for (var i = 0; i < 16; i++) {
    final (_, A, B) = _oklchToOklab(L, c, H);
    final (r, g, b) = _oklabToLinearRgb(L, A, B);
    if (r >= 0 && r <= 1 && g >= 0 && g <= 1 && b >= 0 && b <= 1) {
      return _toColor(r, g, b);
    }
    c *= 0.9;
  }
  final (_, A, B) = _oklchToOklab(L, c, H);
  final (r, g, b) = _oklabToLinearRgb(L, A, B);
  return _toColor(r, g, b);
}

(double, double, double) seedOklch(Color seed) {
  final r = _srgbToLinear(seed.r);
  final g = _srgbToLinear(seed.g);
  final b = _srgbToLinear(seed.b);
  final (L, A, B) = _linearRgbToOklab(r, g, b);
  final (_, C, H) = _oklabToOklch(L, A, B);
  return (L, C, H);
}

/// Escala tonal 50-900 derivada de uma seed, em OKLCH.
class SeedScale {
  const SeedScale._(this.tones);

  factory SeedScale.fromSeed(Color seed, {bool dark = false}) {
    final (_, C, H) = seedOklch(seed);
    final lightness = dark ? _darkLightness : _lightLightness;
    final tones = <int, Color>{};
    for (var i = 0; i < _tones.length; i++) {
      final c = (C * _chromaFactor[i]).clamp(0.0, 0.37);
      tones[_tones[i]] = oklchToColor(lightness[i], c, H);
    }
    return SeedScale._(tones);
  }

  final Map<int, Color> tones;

  Color operator [](int tone) => tones[tone]!;
}

final Map<Color, SeedScale> _lightCache = {};
final Map<Color, SeedScale> _darkCache = {};

/// Escala de uma seed com cache em memória (rebuilds de tema não regeneram).
SeedScale cachedSeedScale(Color seed, {bool dark = false}) {
  final cache = dark ? _darkCache : _lightCache;
  return cache.putIfAbsent(seed, () => SeedScale.fromSeed(seed, dark: dark));
}

double _relLum(Color c) {
  double f(double s) {
    return s <= 0.03928
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

/// Preto ou branco com maior razão de contraste (WCAG) sobre `bg` — escolhe
/// pelo contraste efetivo, não por um limiar de luminância, para cobrir
/// tints claros em tema escuro (cuja luminância fica numa faixa ambígua).
Color onColor(Color bg) {
  final lum = _relLum(bg);
  final contrastWhite = (1.0 + 0.05) / (lum + 0.05);
  final contrastBlack = (lum + 0.05) / 0.05;
  return contrastWhite >= contrastBlack ? Colors.white : Colors.black;
}

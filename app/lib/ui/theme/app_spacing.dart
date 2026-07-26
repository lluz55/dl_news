import 'dart:ui';

import 'package:flutter/material.dart';

/// Tokens de espaçamento/raio (SPEC §9.1) — nunca hardcode um valor de
/// espaçamento num widget; adicione/reuse um token aqui. Acesso via
/// `context.spacing` (extension abaixo).
@immutable
class AppSpacing extends ThemeExtension<AppSpacing> {
  const AppSpacing({
    this.xs = 4,
    this.sm = 8,
    this.md = 16,
    this.lg = 24,
    this.xl = 32,
    this.radius = 12,
    this.radiusLarge = 28,
  });

  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double radius;

  /// Canto expressivo (M3 Expressive) para superfícies grandes — cards de
  /// destaque, bottom sheets, seletor de cor. `radius` continua o padrão
  /// para controles menores (botões, chips, campos de texto).
  final double radiusLarge;

  @override
  AppSpacing copyWith({
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? xl,
    double? radius,
    double? radiusLarge,
  }) =>
      AppSpacing(
        xs: xs ?? this.xs,
        sm: sm ?? this.sm,
        md: md ?? this.md,
        lg: lg ?? this.lg,
        xl: xl ?? this.xl,
        radius: radius ?? this.radius,
        radiusLarge: radiusLarge ?? this.radiusLarge,
      );

  @override
  AppSpacing lerp(ThemeExtension<AppSpacing>? other, double t) {
    if (other is! AppSpacing) return this;
    return AppSpacing(
      xs: lerpDouble(xs, other.xs, t)!,
      sm: lerpDouble(sm, other.sm, t)!,
      md: lerpDouble(md, other.md, t)!,
      lg: lerpDouble(lg, other.lg, t)!,
      xl: lerpDouble(xl, other.xl, t)!,
      radius: lerpDouble(radius, other.radius, t)!,
      radiusLarge: lerpDouble(radiusLarge, other.radiusLarge, t)!,
    );
  }
}

extension AppSpacingContext on BuildContext {
  AppSpacing get spacing =>
      Theme.of(this).extension<AppSpacing>() ?? const AppSpacing();
}

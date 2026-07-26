import 'package:flutter/material.dart';

import 'color/seed_scale.dart';

/// Cores semânticas fora do `ColorScheme` M3 (que só tem error nativo).
/// `success` já existia; `warning`/`danger`/`info` foram adicionados no
/// redesign (SPEC §9.1) e são derivados de escalas OKLCH semânticas fixas
/// (ver `seed_scale.dart`), mantendo consistência com a primary family.
/// Novas adições: `neutral` (estados inativos), `urgent` (alertas críticos
/// acima de `danger`), `note` (informação suave, abaixo de `info`).
/// Tudo via `ThemeExtension` — nunca hardcodar cor num widget.
@immutable
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  const AppStatusColors({
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
    required this.danger,
    required this.onDanger,
    required this.info,
    required this.onInfo,
    required this.neutral,
    required this.onNeutral,
    required this.urgent,
    required this.onUrgent,
    required this.note,
    required this.onNote,
  });

  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color danger;
  final Color onDanger;
  final Color info;
  final Color onInfo;
  final Color neutral;
  final Color onNeutral;
  final Color urgent;
  final Color onUrgent;
  final Color note;
  final Color onNote;

  static AppStatusColors _build(bool dark) {
    Color semantic(Color seed, int tone) =>
        cachedSeedScale(seed, dark: dark)[tone];
    return AppStatusColors(
      success: semantic(Colors.green, 700),
      onSuccess: onColor(cachedSeedScale(Colors.green, dark: dark)[700]),
      warning: semantic(Colors.orange, 700),
      onWarning: onColor(cachedSeedScale(Colors.orange, dark: dark)[700]),
      danger: semantic(Colors.red, 700),
      onDanger: onColor(cachedSeedScale(Colors.red, dark: dark)[700]),
      info: semantic(Colors.blue, 700),
      onInfo: onColor(cachedSeedScale(Colors.blue, dark: dark)[700]),
      neutral: semantic(Colors.blueGrey, 600),
      onNeutral: onColor(cachedSeedScale(Colors.blueGrey, dark: dark)[600]),
      urgent: semantic(Colors.red, 800),
      onUrgent: onColor(cachedSeedScale(Colors.red, dark: dark)[800]),
      note: semantic(Colors.blue, 500),
      onNote: onColor(cachedSeedScale(Colors.blue, dark: dark)[500]),
    );
  }

  static final light = _build(false);
  static final dark = _build(true);

  @override
  AppStatusColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
    Color? danger,
    Color? onDanger,
    Color? info,
    Color? onInfo,
    Color? neutral,
    Color? onNeutral,
    Color? urgent,
    Color? onUrgent,
    Color? note,
    Color? onNote,
  }) =>
      AppStatusColors(
        success: success ?? this.success,
        onSuccess: onSuccess ?? this.onSuccess,
        warning: warning ?? this.warning,
        onWarning: onWarning ?? this.onWarning,
        danger: danger ?? this.danger,
        onDanger: onDanger ?? this.onDanger,
        info: info ?? this.info,
        onInfo: onInfo ?? this.onInfo,
        neutral: neutral ?? this.neutral,
        onNeutral: onNeutral ?? this.onNeutral,
        urgent: urgent ?? this.urgent,
        onUrgent: onUrgent ?? this.onUrgent,
        note: note ?? this.note,
        onNote: onNote ?? this.onNote,
      );

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      neutral: Color.lerp(neutral, other.neutral, t)!,
      onNeutral: Color.lerp(onNeutral, other.onNeutral, t)!,
      urgent: Color.lerp(urgent, other.urgent, t)!,
      onUrgent: Color.lerp(onUrgent, other.onUrgent, t)!,
      note: Color.lerp(note, other.note, t)!,
      onNote: Color.lerp(onNote, other.onNote, t)!,
    );
  }
}

extension AppStatusColorsContext on BuildContext {
  AppStatusColors get statusColors =>
      Theme.of(this).extension<AppStatusColors>() ?? AppStatusColors.light;
}

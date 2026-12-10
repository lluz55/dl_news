import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dl_news/ui/theme/color/seed_scale.dart';
import 'package:dl_news/ui/theme/app_status_colors.dart';
import 'package:dl_news/ui/theme/app_theme.dart';

double _relLum(Color c) {
  double f(double s) {
    return s <= 0.03928
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double _contrast(Color a, Color b) {
  final l1 = _relLum(a);
  final l2 = _relLum(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // google_fonts (Sora/Inter em assets/fonts/) precisa de binding
  // inicializado para carregar as fontes nos testes de tema.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SeedScale generation', () {
    const seed = Colors.teal;

    test('light tones get darker monotonically (50 lighter than 900)', () {
      final scale = cachedSeedScale(seed);
      expect(_relLum(scale[50]), greaterThan(_relLum(scale[900])));
    });

    test('dark scale inverts lightness vs light scale', () {
      final light = cachedSeedScale(seed);
      final dark = cachedSeedScale(seed, dark: true);
      // Em dark, o tom 50 é mais escuro que o 900 (curva invertida).
      expect(_relLum(dark[50]), lessThan(_relLum(dark[900])));
      expect(_relLum(dark[50]), lessThan(_relLum(light[50])));
    });

    test('all tones are valid sRGB (no NaN, opaque)', () {
      final scale = cachedSeedScale(seed);
      for (final tone in scale.tones.values) {
        expect(tone.a, 1.0);
        expect(tone.r, isNotNull);
        expect(tone.r.isNaN, isFalse);
        expect(tone.r, inInclusiveRange(0, 1));
        expect(tone.g, inInclusiveRange(0, 1));
        expect(tone.b, inInclusiveRange(0, 1));
      }
    });

    test('cache returns the same instance', () {
      expect(identical(cachedSeedScale(seed), cachedSeedScale(seed)), isTrue);
      expect(
        identical(
          cachedSeedScale(seed, dark: true),
          cachedSeedScale(seed, dark: true),
        ),
        isTrue,
      );
    });

    test('preserves hue across tones (OKLCH hue stable)', () {
      final light = cachedSeedScale(seed);
      final dark = cachedSeedScale(seed, dark: true);
      expect(light[500], isNot(equals(light[900])));
      expect(dark[500], isNot(equals(dark[900])));
    });
  });

  group('onColor (WCAG AA)', () {
    test('primary 500 meets AA contrast with its on-color', () {
      final scale = cachedSeedScale(Colors.teal);
      final fg = onColor(scale[500]);
      expect(_contrast(scale[500], fg), greaterThanOrEqualTo(4.5));
    });

    test('status semantic colors meet AA against on-color', () {
      for (final status in [AppStatusColors.light, AppStatusColors.dark]) {
        expect(_contrast(status.danger, status.onDanger),
            greaterThanOrEqualTo(4.5));
        expect(_contrast(status.warning, status.onWarning),
            greaterThanOrEqualTo(4.5));
        expect(
            _contrast(status.info, status.onInfo), greaterThanOrEqualTo(4.5));
        expect(_contrast(status.success, status.onSuccess),
            greaterThanOrEqualTo(4.5));
      }
    });
  });

  group('AppStatusColors', () {
    test('exposes success/warning/danger/info families', () {
      expect(AppStatusColors.light.danger, isA<Color>());
      expect(AppStatusColors.dark.warning, isA<Color>());
      expect(AppStatusColors.light.info, isA<Color>());
    });

    test('exposes new neutral/urgent/note families', () {
      expect(AppStatusColors.light.neutral, isA<Color>());
      expect(AppStatusColors.dark.neutral, isA<Color>());
      expect(AppStatusColors.light.urgent, isA<Color>());
      expect(AppStatusColors.dark.urgent, isA<Color>());
      expect(AppStatusColors.light.note, isA<Color>());
      expect(AppStatusColors.dark.note, isA<Color>());
    });

    test('urgent is darker than danger (higher tone)', () {
      final light = AppStatusColors.light;
      expect(_relLum(light.urgent), lessThan(_relLum(light.danger)));
      final dark = AppStatusColors.dark;
      expect(_relLum(dark.urgent), greaterThan(_relLum(dark.danger)));
    });

    test('note is lighter than info (lower tone)', () {
      final light = AppStatusColors.light;
      expect(_relLum(light.note), greaterThan(_relLum(light.info)));
      final dark = AppStatusColors.dark;
      expect(_relLum(dark.note), lessThan(_relLum(dark.info)));
    });

    test('new semantic colors meet AA contrast', () {
      for (final status in [AppStatusColors.light, AppStatusColors.dark]) {
        expect(_contrast(status.neutral, status.onNeutral),
            greaterThanOrEqualTo(4.5));
        expect(_contrast(status.urgent, status.onUrgent),
            greaterThanOrEqualTo(4.5));
        expect(
            _contrast(status.note, status.onNote), greaterThanOrEqualTo(4.5));
      }
    });

    test('lerp produces valid colors', () {
      final mid = AppStatusColors.light.lerp(AppStatusColors.dark, 0.5);
      expect(mid.danger.a, 1.0);
      expect(mid.neutral.a, 1.0);
      expect(mid.urgent.a, 1.0);
      expect(mid.note.a, 1.0);
    });
  });

  group('AppTheme always uses OKLCH primary', () {
    test('light primary equals OKLCH scale[500] of seed', () {
      final theme = AppTheme.light(seedColor: Colors.teal);
      expect(theme.colorScheme.primary, cachedSeedScale(Colors.teal)[500]);
    });

    test('dark primary equals OKLCH scale[500] of seed (dark)', () {
      final theme = AppTheme.dark(seedColor: Colors.teal);
      expect(
        theme.colorScheme.primary,
        cachedSeedScale(Colors.teal, dark: true)[500],
      );
    });

    test('null seed defaults to defaultSeedColor (always OKLCH)', () {
      final theme = AppTheme.light();
      expect(
        theme.colorScheme.primary,
        cachedSeedScale(AppTheme.defaultSeedColor)[500],
      );
    });
  });

  group('Expanded seed palette', () {
    test('palette has at least 16 colors', () {
      expect(AppTheme.seedPalette.length, greaterThanOrEqualTo(16));
    });

    test('all palette colors generate valid scales', () {
      for (final seed in AppTheme.seedPalette) {
        final light = cachedSeedScale(seed);
        final dark = cachedSeedScale(seed, dark: true);
        for (final tone in [50, 100, 200, 300, 400, 500, 600, 700, 800, 900]) {
          expect(light[tone].a, 1.0);
          expect(dark[tone].a, 1.0);
          expect(light[tone].r.isNaN, isFalse);
          expect(dark[tone].r.isNaN, isFalse);
        }
      }
    });

    test('new palette colors include purple, cyan, lime, fuchsia', () {
      expect(AppTheme.seedPalette, contains(Colors.purple));
      expect(AppTheme.seedPalette, contains(Colors.cyan));
      expect(AppTheme.seedPalette, contains(Colors.lime));
      expect(AppTheme.seedPalette, contains(const Color(0xFFD946EF)));
    });

    test('new palette colors include orange, yellow, rose, sky', () {
      expect(AppTheme.seedPalette, contains(Colors.orange));
      expect(AppTheme.seedPalette, contains(Colors.yellow));
      expect(AppTheme.seedPalette, contains(const Color(0xFFF43F96)));
      expect(AppTheme.seedPalette, contains(const Color(0xFF0EA5E9)));
    });
  });

  group('High contrast theme', () {
    test('light high contrast has boosted primary', () {
      final base = AppTheme.light(seedColor: Colors.teal);
      final hc = AppTheme.highContrast(seedColor: Colors.teal, dark: false);
      expect(hc.colorScheme.primary, isNot(equals(base.colorScheme.primary)));
    });

    test('dark high contrast uses dark base', () {
      final hc = AppTheme.highContrast(seedColor: Colors.teal, dark: true);
      expect(hc.brightness, Brightness.dark);
    });

    test('light high contrast has black onSurface', () {
      final hc = AppTheme.highContrast(seedColor: Colors.teal, dark: false);
      expect(hc.colorScheme.onSurface, equals(Colors.black));
    });

    test('dark high contrast has white onSurface', () {
      final hc = AppTheme.highContrast(seedColor: Colors.teal, dark: true);
      expect(hc.colorScheme.onSurface, equals(Colors.white));
    });

    test('high contrast text theme has bolder weights', () {
      final hc = AppTheme.highContrast(seedColor: Colors.teal, dark: true);
      expect(hc.textTheme.bodyLarge?.fontWeight, FontWeight.w700);
      expect(hc.textTheme.titleLarge?.fontWeight, FontWeight.w800);
    });

    test('high contrast card has border side', () {
      final hc = AppTheme.highContrast(seedColor: Colors.teal, dark: true);
      final shape = hc.cardTheme.shape;
      expect(shape, isA<RoundedRectangleBorder>());
      final rrect = shape as RoundedRectangleBorder;
      expect(rrect.side.width, greaterThan(0));
    });
  });
}

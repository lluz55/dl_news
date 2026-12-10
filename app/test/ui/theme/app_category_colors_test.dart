import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dl_news/domain/feed_source_settings.dart';
import 'package:dl_news/domain/rss/rss_category.dart';
import 'package:dl_news/ui/theme/app_category_colors.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppCategoryColors', () {
    test('light e dark têm as mesmas categorias com cores distintas', () {
      for (final source in FeedSource.values) {
        final light = AppCategoryColors.light.feed(source);
        final dark = AppCategoryColors.dark.feed(source);
        expect(light.color, isNot(equals(dark.color)),
            reason: 'feed ${source.name}: light/dark deveriam diferir');
        expect(light.color.toARGB32(), isNot(equals(dark.onColor.toARGB32())));
      }
      for (final category in RssCategory.values) {
        final light = AppCategoryColors.light.rssCategory(category);
        final dark = AppCategoryColors.dark.rssCategory(category);
        expect(light.color, isNot(equals(dark.color)),
            reason: 'rss ${category.name}: light/dark deveriam diferir');
      }
    });

    test('categorias RSS têm cores saturadas distintas entre si', () {
      final colors = RssCategory.values
          .map((c) => AppCategoryColors.light.rssCategory(c).color.toARGB32())
          .toSet();
      expect(colors.length, RssCategory.values.length,
          reason: 'cada categoria RSS deveria ter cor própria');
    });

    test('onColor/onSoft têm contraste WCAG AA (>= 4.5) em ambas as cores', () {
      for (final dark in [false, true]) {
        final palette = dark ? AppCategoryColors.dark : AppCategoryColors.light;
        final all = <CategoryColor>[
          for (final s in FeedSource.values) palette.feed(s),
          for (final c in RssCategory.values) palette.rssCategory(c),
        ];
        for (final c in all) {
          expect(_contrast(c.onColor, c.color), greaterThanOrEqualTo(4.5),
              reason: 'onColor sobre color (dark=$dark)');
          expect(_contrast(c.onSoft, c.soft), greaterThanOrEqualTo(4.5),
              reason: 'onSoft sobre soft (dark=$dark)');
        }
      }
    });

    test('depthColors tem 6 cores distintas e vibrantes', () {
      for (final dark in [false, true]) {
        final palette = dark ? AppCategoryColors.dark : AppCategoryColors.light;
        expect(palette.depthColors.length, 6);
        expect(palette.depthColors.map((c) => c.toARGB32()).toSet().length, 6);
        for (final c in palette.depthColors) {
          expect(c.a, greaterThan(0.9), reason: 'opaca');
        }
      }
    });
  });
}

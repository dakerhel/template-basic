import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/core/theme/app_color_palette.dart';
import 'package:my_app/core/theme/app_theme.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = l1 > l2 ? l1 : l2;
  final darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

final _m3DefaultPurpleLeaks = <Color>{
  Color(0xFF4A4458),
  Color(0xFFE8DEF8),
  Color(0xFF6750A4),
  Color(0xFFD0BCFF),
  Color(0xFF1D1B20),
  Color(0xFFF3EDF7),
  Color(0xFFFEF7FF),
};

void _expectNoM3PurpleLeaks(ColorScheme scheme, String label) {
  final checked = <String, Color>{
    'secondaryContainer': scheme.secondaryContainer,
    'tertiary': scheme.tertiary,
    'surfaceContainer': scheme.surfaceContainer,
    'surfaceContainerLow': scheme.surfaceContainerLow,
    'surfaceContainerHigh': scheme.surfaceContainerHigh,
  };
  for (final entry in checked.entries) {
    expect(
      _m3DefaultPurpleLeaks.contains(entry.value),
      isFalse,
      reason: '$label ${entry.key} leaked M3 default color ${entry.value}',
    );
  }
}

void main() {
  group('AppColorPalette & ColorScheme Integrity Tests', () {
    for (final palette in AppColorPalette.values) {
      test('Palette ${palette.nameEn} produces valid Light ColorScheme with WCAG AA contrast', () {
        final scheme = palette.toColorScheme(brightness: Brightness.light);

        expect(scheme.brightness, Brightness.light);
        expect(scheme.onPrimary != scheme.primary, isTrue);

        expect(
          _contrastRatio(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
          reason: 'Light ${palette.nameEn} primary/onPrimary contrast',
        );
        expect(
          _contrastRatio(scheme.primary, scheme.surface),
          greaterThanOrEqualTo(4.2),
          reason: 'Light ${palette.nameEn} primary/surface contrast',
        );
        expect(
          _contrastRatio(scheme.primary, scheme.surfaceContainerHighest),
          greaterThanOrEqualTo(4.5),
          reason: 'Light ${palette.nameEn} primary/card contrast',
        );
        expect(
          _contrastRatio(scheme.secondary, scheme.onSecondary),
          greaterThanOrEqualTo(4.5),
          reason: 'Light ${palette.nameEn} secondary/onSecondary contrast',
        );
        expect(
          _contrastRatio(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(7.0),
          reason: 'Light ${palette.nameEn} onSurface/surface contrast',
        );
        expect(
          _contrastRatio(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: 'Light ${palette.nameEn} primaryContainer contrast',
        );
        expect(
          _contrastRatio(scheme.onSecondaryContainer, scheme.secondaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: 'Light ${palette.nameEn} secondaryContainer contrast',
        );
        _expectNoM3PurpleLeaks(scheme, 'Light ${palette.nameEn}');
      });

      test('Palette ${palette.nameEn} produces valid Dark ColorScheme with WCAG AA contrast', () {
        final scheme = palette.toColorScheme(brightness: Brightness.dark);

        expect(scheme.brightness, Brightness.dark);
        expect(
          _contrastRatio(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
          reason: 'Dark ${palette.nameEn} primary/onPrimary contrast',
        );
        expect(
          _contrastRatio(scheme.primary, scheme.surface),
          greaterThanOrEqualTo(4.2),
          reason: 'Dark ${palette.nameEn} primary/surface contrast',
        );
        expect(
          _contrastRatio(scheme.secondary, scheme.onSecondary),
          greaterThanOrEqualTo(4.5),
          reason: 'Dark ${palette.nameEn} secondary/onSecondary contrast',
        );
        expect(
          _contrastRatio(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(7.0),
          reason: 'Dark ${palette.nameEn} onSurface/surface contrast',
        );
        expect(
          _contrastRatio(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: 'Dark ${palette.nameEn} primaryContainer contrast',
        );
        expect(
          _contrastRatio(scheme.onSecondaryContainer, scheme.secondaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: 'Dark ${palette.nameEn} secondaryContainer contrast',
        );
        _expectNoM3PurpleLeaks(scheme, 'Dark ${palette.nameEn}');
      });

      test('Palette ${palette.nameEn} produces pure black surface and valid contrast in OLED mode', () {
        final scheme = palette.toColorScheme(
          brightness: Brightness.dark,
          isOled: true,
        );

        expect(scheme.surface, const Color(0xFF000000));
        expect(
          _contrastRatio(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(scheme.secondary, scheme.onSecondary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(7.0),
        );
        _expectNoM3PurpleLeaks(scheme, 'OLED ${palette.nameEn}');
      });
    }

    test('All palettes have unique ids', () {
      final ids = AppColorPalette.values.map((p) => p.id).toSet();
      expect(ids.length, AppColorPalette.values.length);
    });

    test('AppTheme.light and AppTheme.dark build ThemeData without crashing', () {
      for (final palette in AppColorPalette.values) {
        final lightTheme = AppTheme.light(palette: palette, fontFamily: 'Inter');
        final darkTheme = AppTheme.dark(
          palette: palette,
          fontFamily: 'Inter',
          isOled: false,
        );
        final oledTheme = AppTheme.dark(
          palette: palette,
          fontFamily: 'Inter',
          isOled: true,
        );

        expect(lightTheme.colorScheme.brightness, Brightness.light);
        expect(darkTheme.colorScheme.brightness, Brightness.dark);
        expect(oledTheme.colorScheme.surface, const Color(0xFF000000));
      }
    });
  });
}

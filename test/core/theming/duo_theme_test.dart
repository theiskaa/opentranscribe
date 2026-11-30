import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/core/theming/app_theme.dart';
import 'package:opentranscribe/core/theming/app_theme_family.dart';
import 'package:opentranscribe/core/theming/contrast.dart';

void main() {
  test('the default pane ground stays monochrome in both appearances', () {
    for (final theme in [AppTheme.defaultLight, AppTheme.defaultDark]) {
      final grouped = theme.duo.surfaceGrouped;
      expect(grouped.r, grouped.g);
      expect(grouped.g, grouped.b);
    }
  });

  for (final family in AppThemeFamily.all) {
    for (final theme in [family.light, family.darkOrLight]) {
      final dark = theme.brightness == Brightness.dark;
      test('${family.id} ${theme.brightness.name} keeps the pane ground and hairline readable', () {
        final duo = theme.duo;
        final tint = Color.alphaBlend(
          theme.text.withValues(alpha: dark ? 0.06 : 0.04),
          theme.background,
        );
        expect(duo.surfaceGrouped, tint);
        expect(contrastRatio(theme.text, duo.surfaceGrouped), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(theme.textSecondary, duo.surfaceGrouped), greaterThanOrEqualTo(3));
        expect(duo.separator.a, closeTo(theme.hairline.a * 0.6, 0.001));
        expect(duo.separator.withValues(alpha: 1), theme.hairline.withValues(alpha: 1));
      });
    }
  }
}

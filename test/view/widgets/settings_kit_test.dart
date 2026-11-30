import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opentranscribe/core/theming/app_theme.dart';
import 'package:opentranscribe/core/theming/duo_theme.dart';
import 'package:opentranscribe/core/theming/type_scale.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/view/widgets/duo_style.dart';
import 'package:opentranscribe/view/widgets/settings_kit.dart';

void main() {
  final tokens = AppTheme.defaultLight.settings;
  final ambient = AppType.body.height;

  group('selectableRowHeight (what a dropdown places its popup by)', () {
    test(
      'a flagged row is its tile plus the row padding, the tile being taller than the label',
      () {
        final height = selectableRowHeight(
          tokens,
          scaler: TextScaler.noScaling,
          ambientHeight: ambient,
          tile: true,
        );
        expect(height, tokens.iconTileSize + tokens.rowPadding.vertical);
      },
    );

    test('a plain row is its label line plus the row padding, not a tile it does not draw', () {
      final height = selectableRowHeight(
        tokens,
        scaler: TextScaler.noScaling,
        ambientHeight: ambient,
        tile: false,
      );
      expect(height, closeTo(15 * 1.45 + tokens.rowPadding.vertical, 1e-9));
    });

    test('larger text grows the label past the tile, and the row with it', () {
      final height = selectableRowHeight(
        tokens,
        scaler: const TextScaler.linear(2),
        ambientHeight: ambient,
        tile: true,
      );
      expect(height, closeTo(30 * 1.45 + tokens.rowPadding.vertical, 1e-9));
    });
  });

  test('a row hairline starts under the label, past the padding, the tile and its gap', () {
    expect(tokens.dividerInset, 60);
  });
  test('Duo dropdown placement uses the actual inner display tile size', () {
    expect(
      selectableRowHeight(
        tokens,
        scaler: TextScaler.noScaling,
        ambientHeight: ambient,
        tile: true,
        inner: true,
      ),
      DuoTheme.groupIcon + tokens.rowPadding.vertical,
    );
  });

  group('settings tokens', () {
    final theme = AppTheme.defaultLight;

    test('a phone or the cover keeps the theme settings card, tile and row', () {
      final phone = SettingsTokens.resolve(theme, inner: false);
      expect(phone.cardRadius, tokens.cardRadius);
      expect(phone.cardFill, tokens.cardBackground);
      expect(phone.cardBorder, BorderSide(color: tokens.cardBorder));
      expect(phone.dividerStart, tokens.dividerInset);
      expect(phone.dividerColor, tokens.dividerColor);
      expect(phone.tileSize, tokens.iconTileSize);
      expect(phone.accentTileFill, tokens.iconTileBackground);
      expect(phone.tileGlyph, theme.text);
      expect(phone.rowPadding, isNull);
      expect(phone.rowMinHeight, 0);
    });

    test('a phone action row washes its tint behind a glyph drawn in that tint', () {
      final phone = SettingsTokens.resolve(theme, inner: false);
      expect(phone.actionGlyph(theme.danger), theme.danger);
      expect(phone.actionTile(theme.danger), theme.danger.withValues(alpha: AppAlpha.wash));
      expect(phone.actionGlyph(null), theme.text);
      expect(phone.actionTile(null), isNull);
    });

    test('the inner display groups rows on solid tiles with glyphs drawn on the fill', () {
      final inner = SettingsTokens.resolve(theme, inner: true);
      expect(inner.cardFill, theme.duo.surfaceGrouped);
      expect(inner.cardBorder, BorderSide.none);
      expect(inner.tileSize, DuoTheme.groupIcon);
      expect(inner.accentTileFill, theme.accent);
      expect(inner.tileGlyph, theme.onAccent);
      expect(inner.actionTile(theme.danger), theme.danger);
      expect(inner.actionGlyph(theme.danger), theme.onDanger);
      expect(inner.textInset, 0);
    });
  });
}

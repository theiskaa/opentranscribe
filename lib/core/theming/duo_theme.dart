import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/type_scale.dart';

final class DuoTheme {
  const DuoTheme({
    required this.surfaceGrouped,
    required this.pressedFill,
    required this.separator,
    required this.controlSurface,
  });

  factory DuoTheme.fromBase({
    required Brightness brightness,
    required Color background,
    required Color text,
    required Color accent,
    required Color hairline,
  }) {
    final dark = brightness == Brightness.dark;
    return DuoTheme(
      surfaceGrouped: Color.alphaBlend(text.withValues(alpha: dark ? 0.06 : 0.04), background),
      pressedFill: accent.withValues(alpha: dark ? 0.12 : 0.08),
      separator: hairline.withValues(alpha: hairline.a * 0.6),
      controlSurface: background.withValues(alpha: 0.85),
    );
  }

  final Color surfaceGrouped;
  final Color pressedFill;
  final Color separator;
  final Color controlSurface;

  static const buttonHeight = 50.0;
  static const buttonRadius = 25.0;
  static const groupRadius = 14.0;
  static const groupRowHeight = 52.0;
  static const groupInset = 16.0;
  static const groupIcon = 30.0;
  static const groupIconRadius = 8.0;
  static const emptyGlyph = 56.0;
  static const emptyMeasure = 320.0;
  static const emptyAlignment = Alignment(0, -0.1);

  static final sheetTitle = AppType.title.copyWith(fontSize: 22, fontWeight: FontWeight.w600);
  static final sheetSubtitle = AppType.subhead.copyWith(fontSize: 15);
  static final primaryLabel = AppType.callout.copyWith(fontSize: 17, fontWeight: FontWeight.w600);
  static final emptyTitle = AppType.title.copyWith(fontSize: 20, fontWeight: FontWeight.w600);

  static final journalTitle = AppType.display2.copyWith(fontSize: 30, height: 1.15);
  static final detailTitle = AppType.display2.copyWith(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    height: 1.15,
  );
  static final body = AppType.body.copyWith(fontSize: 19, height: 1.45);
  static final shortBody = AppType.body.copyWith(fontSize: 22, height: 1.5);
  static final rowTitle = AppType.body.copyWith(fontSize: 17, height: 1.2);
  static final metadata = AppType.footnote.copyWith(fontSize: 14, height: 1.3);
  static const pageTop = AppSpacing.xxxl;
  static const headerHeight = 72.0;
  static const metadataBaseline = 60.0;
  static const stripTop = 84.0;
  static const bodyTop = 172.0;
  static const rowInset = 4.0;
  static const shortBodyLimit = 280;
  static const recentDays = 14;
  static const previewLines = 2;
  static final preview = AppType.subhead.copyWith(fontSize: 15, height: 1.2);
  static final rowMetadata = AppType.footnote.copyWith(fontSize: 13, height: 1.2);
  static final section = AppType.footnote.copyWith(fontWeight: FontWeight.w600, height: 1.3);
}

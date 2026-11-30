import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/app_theme.dart';
import 'package:opentranscribe/core/theming/type_scale.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';
import 'package:opentranscribe/view/layouts/recorder/components/recorder_pose.dart';

import '../support/fake_display_channels.dart';

PaneLayout layoutFor(Map<String, Object?> wire, {double body = 17, Size? window}) {
  final signal = DisplayWire.decode(wire);
  return paneLayoutFor(
    PaneInputs(
      size: window ?? signal.size,
      padding: signal.padding,
      signal: signal,
      bodySize: body,
      closedContentWidth: AppDuo.closedContentWidth,
    ),
  );
}

Map<RecorderBlock, Rect> blocksFor(
  PaneLayout layout, {
  double continuing = 0,
  double notice = 0,
  TextDirection direction = TextDirection.ltr,
}) => recorderBlockRects(
  layout,
  heights: {
    RecorderBlock.header:
        76 +
        (layout.recorder.arrangement == RecorderArrangement.column
            ? layout.leading.padding.top
            : 0),
    RecorderBlock.continuing: continuing,
    RecorderBlock.wave: 96,
    RecorderBlock.words: 98.6,
    RecorderBlock.notice: notice,
    RecorderBlock.controls: 52,
  },
  barHeight: 52,
  direction: direction,
  languageSize: const Size(44, 44),
);

void main() {
  for (final (name, wire) in [
    ('regular iPhone', DisplayWire.iphone),
    ('cover', DisplayWire.cover),
    ('unsupported iPhone', DisplayWire.unsupported),
  ]) {
    test('the $name permission state retains the whole window and its safe insets', () {
      final layout = layoutFor(wire);
      expect(recorderPermissionPane(layout), layout.leading);
    });
  }

  for (final (name, wire) in [('book', DisplayWire.bookWide), ('laptop', DisplayWire.laptop)]) {
    test('the $name permission state and its action stay clear of the fold', () {
      final layout = layoutFor(wire);
      final pane = recorderPermissionPane(layout);
      expect(pane.rect.overlaps(layout.fold!.rect), isFalse);
      expect(pane.rect, centeredRecorderRegion(layout));
      expect(pane.padding, EdgeInsets.zero);
    });
  }

  test('overflowing phone content keeps controls below the words like the original column', () {
    final layout = layoutFor(DisplayWire.iphone);
    final blocks = recorderBlockRects(
      layout,
      heights: const {
        RecorderBlock.header: 138,
        RecorderBlock.continuing: 30,
        RecorderBlock.wave: 96,
        RecorderBlock.words: 700,
        RecorderBlock.notice: 100,
        RecorderBlock.controls: 52,
      },
      barHeight: 52,
      direction: TextDirection.ltr,
    );
    expect(blocks[RecorderBlock.continuing]!.top, 138);
    expect(blocks[RecorderBlock.words]!.bottom, 980);
    expect(blocks[RecorderBlock.notice]!.top, 980);
    expect(blocks[RecorderBlock.controls]!.top, 1080);
  });

  for (final (name, wire) in [
    ('regular iPhone', DisplayWire.iphone),
    ('unsupported iPhone', DisplayWire.unsupported),
    ('cover', DisplayWire.cover),
  ]) {
    test('the $name retains the clock, band, words and controls at their phone positions', () {
      final layout = layoutFor(wire);
      final blocks = blocksFor(layout, continuing: 30, notice: 40);
      final signal = DisplayWire.decode(wire);
      final header = 76 + signal.padding.top;
      final body = signal.size.height - header;
      final bottom = signal.padding.bottom + 20;
      final free = body - 30 - 96 - 16 - 98.6 - 40 - 52 - bottom;
      final waveTop = header + free * 45 / 87 + 30;
      final left = signal.padding.left + 40;
      final width = signal.size.width - signal.padding.horizontal - 80;
      expect(layout.recorder.arrangement, RecorderArrangement.column);
      expect(blocks[RecorderBlock.header], Rect.fromLTWH(0, 0, signal.size.width, header));
      expect(blocks[RecorderBlock.wave], Rect.fromLTWH(left, waveTop, width, 96));
      expect(blocks[RecorderBlock.words], Rect.fromLTWH(left, waveTop + 112, width, 98.6));
      expect(blocks[RecorderBlock.controls]!.bottom, signal.size.height - bottom);
      expect(blocks[RecorderBlock.notice]!.bottom, blocks[RecorderBlock.controls]!.top);
      expect(
        blocks[RecorderBlock.language]!.left,
        signal.size.width - signal.padding.right - 12 - 44,
      );
      expect(blocks[RecorderBlock.language]!.top, signal.padding.top + 4);
    });
  }

  test('the flat wide recorder seats its language menu atop the side column', () {
    final language = recorderLanguageRect(
      layoutFor(DisplayWire.flatWide),
      size: const Size(44, 44),
      barHeight: 52,
      direction: TextDirection.ltr,
    );
    expect(language.top, 136);
    expect(language.center.dx, 909);
  });

  test('flat recording uses one centered region across both safe halves', () {
    for (final wire in [DisplayWire.flatWide, DisplayWire.flatTall]) {
      final layout = layoutFor(wire);
      final region = centeredRecorderRegion(layout);
      expect(region, layout.recorder.first.expandToInclude(layout.recorder.second!));
      final side = layout.sideColumn;
      if (side != null) expect(region.overlaps(side.rect), isFalse);
    }
  });

  test('a physical fold keeps the whole recording stack within one usable panel', () {
    for (final wire in [DisplayWire.bookWide, DisplayWire.laptop]) {
      final layout = layoutFor(wire);
      final region = centeredRecorderRegion(layout);
      expect(region.overlaps(layout.fold!.rect), isFalse);
      expect([layout.recorder.first, layout.recorder.second], contains(region));
    }
  });

  test('large text keeps recording and permission content in one fold-free panel', () {
    for (final wire in [DisplayWire.bookWide, DisplayWire.laptop]) {
      final normal = layoutFor(wire);
      final large = layoutFor(wire, body: 40);
      final region = centeredRecorderRegion(large);
      expect(region, centeredRecorderRegion(normal));
      expect(region.overlaps(large.fold!.rect), isFalse);
      expect(recorderPermissionPane(large).rect, region);
    }
  });

  group('the Duo recorder stack', () {
    final recorder = AppTheme.defaultLight.recorder;
    double line(TextStyle style, {double scale = 1}) =>
        style.fontSize! * scale * AppType.lineHeightOf(style, const TextStyle());
    Map<RecorderBlock, double> phoneHeights({
      double continuing = 0,
      double notice = 0,
      double scale = 1,
    }) => {
      RecorderBlock.header:
          line(AppType.timer, scale: scale) + AppSpacing.xxs + line(AppType.eyebrow, scale: scale),
      RecorderBlock.continuing: continuing,
      RecorderBlock.wave: recorder.waveformHeight,
      RecorderBlock.words: line(AppType.body, scale: scale) * 4,
      RecorderBlock.notice: notice,
      RecorderBlock.controls: recorder.controlSize,
    };
    final poses = [
      ('flat wide', DisplayWire.flatWide),
      ('book', DisplayWire.bookWide),
      ('flat tall', DisplayWire.flatTall),
      ('laptop', DisplayWire.laptop),
    ];

    double stackHeight(Map<RecorderBlock, double> heights) =>
        AppRecorderLayout.verticalInset * 2 +
        centeredRecorderOrder.fold(
          0.0,
          (sum, block) => sum + centeredRecorderGap(block) + (heights[block] ?? 0),
        );

    for (final (name, wire) in poses) {
      test('$name stacks timer, band, words and controls on one column and centerline', () {
        final region = centeredRecorderRegion(layoutFor(wire));
        final column = centeredRecorderColumn(region);
        expect(column.center.dx, closeTo(region.center.dx, 0.001));
        expect(column.left, greaterThanOrEqualTo(region.left + AppRecorderLayout.columnInset));
      });

      test('$name holds the whole live take with its controls inside the fold-free region', () {
        final layout = layoutFor(wire);
        final region = centeredRecorderRegion(layout);
        expect(stackHeight(phoneHeights(continuing: 30)), lessThanOrEqualTo(region.height));
        final fold = layout.fold?.rect;
        if (fold != null) expect(region.overlaps(fold), isFalse);
      });

      test('$name reads at the widest phone recorder width', () {
        final region = centeredRecorderRegion(layoutFor(wire));
        expect(centeredRecorderColumn(region).width, AppRecorderLayout.contentWidth);
      });
    }

    test('the band sits a phone gap above the words and both groups breathe equally', () {
      expect(centeredRecorderGap(RecorderBlock.words), AppSpacing.lg);
      expect(centeredRecorderGap(RecorderBlock.continuing), AppSpacing.xxxl);
      expect(centeredRecorderGap(RecorderBlock.notice), AppSpacing.xxxl);
    });

    test('a continuation line and a notice sit flush on the blocks they introduce', () {
      expect(centeredRecorderGap(RecorderBlock.wave), 0);
      expect(centeredRecorderGap(RecorderBlock.controls), 0);
      expect(centeredRecorderGap(RecorderBlock.header), 0);
    });

    test('a region narrower than a phone keeps the phone recorder insets on both sides', () {
      const region = Rect.fromLTWH(100, 0, 380, 600);
      final column = centeredRecorderColumn(region);
      expect(column.left - region.left, AppRecorderLayout.columnInset);
      expect(region.right - column.right, AppRecorderLayout.columnInset);
    });
  });

  test('the recorder centres on the regular inner display and wherever it spans the display', () {
    for (final arrangement in RecorderArrangement.values) {
      expect(recorderCentered(innerDisplay: true, regular: true, arrangement: arrangement), isTrue);
      expect(
        recorderCentered(innerDisplay: false, regular: true, arrangement: arrangement),
        arrangement != RecorderArrangement.column,
      );
    }
  });

  test('a phone, the cover and the compact inner display keep the phone recorder', () {
    for (final (innerDisplay, regular) in [(false, false), (false, true), (true, false)]) {
      expect(
        recorderCentered(
          innerDisplay: innerDisplay,
          regular: regular,
          arrangement: RecorderArrangement.column,
        ),
        isFalse,
      );
    }
  });

  test('a cover or large-text column retains its complete recording region', () {
    for (final layout in [
      layoutFor(DisplayWire.cover),
      layoutFor(DisplayWire.flatWide, body: 40),
    ]) {
      expect(centeredRecorderRegion(layout), layout.recorder.first);
    }
  });

  test('large text retains the phone column on the inner display', () {
    final layout = layoutFor(DisplayWire.flatWide, body: 40);
    final blocks = blocksFor(layout);
    expect(layout.recorder.arrangement, RecorderArrangement.column);
    expect(blocks[RecorderBlock.header]!.width, 951);
    expect(blocks[RecorderBlock.words]!.top, blocks[RecorderBlock.wave]!.bottom + 16);
  });

  test('a stale reading lays out the current cover size as a phone column', () {
    final layout = layoutFor(DisplayWire.bookWide, window: const Size(466, 678));
    final blocks = blocksFor(layout);
    expect(layout.recorder.arrangement, RecorderArrangement.column);
    expect(blocks[RecorderBlock.header]!.width, 466);
    expect(blocks[RecorderBlock.controls]!.bottom, 624);
    expect(blocks[RecorderBlock.words]!.top, blocks[RecorderBlock.wave]!.bottom + 16);
  });

  test('a compact Split View half keeps the phone arrangement inside its safe edges', () {
    final layout = layoutFor(
      DisplayWire.splitHalf(
        width: 475,
        height: 669,
        insets: DisplayWire.insets(0, 0, 34, 84),
        barSide: 'right',
        division: DisplayWire.region('division', 456, 0, 19, 669),
      ),
    );
    final blocks = blocksFor(layout);
    expect(layout.recorder.arrangement, RecorderArrangement.column);
    expect(blocks[RecorderBlock.wave]!.left, 40);
    expect(blocks[RecorderBlock.wave]!.right, 351);
    expect(blocks[RecorderBlock.language]!.right, 379);
  });

  test('a physical left status column takes the language menu in either reading direction', () {
    final layout = layoutFor({
      ...DisplayWire.flatWide,
      'barSide': 'left',
      'insets': DisplayWire.insets(0, 84, 34, 0),
      'regions': [DisplayWire.region('occlusion', 0, 0, 84, 124)],
    });
    Rect language(TextDirection direction) =>
        recorderLanguageRect(layout, size: const Size(44, 44), barHeight: 52, direction: direction);
    expect(language(TextDirection.ltr), language(TextDirection.rtl));
    expect(language(TextDirection.ltr).center.dx, 42);
    expect(language(TextDirection.ltr).top, 136);
  });

  test('a phone language button mirrors within the safe content band', () {
    final layout = layoutFor(DisplayWire.cover);
    final blocks = blocksFor(layout, direction: TextDirection.rtl);
    expect(blocks[RecorderBlock.language]!.left, 12);
  });
}

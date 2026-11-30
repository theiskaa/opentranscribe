import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/app_motion.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';

import '../../support/display_fixtures.dart';
import '../../support/fake_display_channels.dart';

void main() {
  test('only a settled reading with a division record is the inner display, folded or flat', () {
    for (final (wire, expected) in [
      (DisplayWire.iphone, false),
      (DisplayWire.cover, false),
      (DisplayWire.unsupported, false),
      (DisplayWire.flatWide, true),
      (DisplayWire.bookWide, true),
      (DisplayWire.flatTall, true),
      (DisplayWire.laptop, true),
    ]) {
      final signal = DisplayWire.decode(wire);
      expect(duoInnerDisplay(signal, signal.size), expected);
    }
  });

  test('a regular wide window without a division record never passes for the inner display', () {
    final signal = DisplayWire.decode({...DisplayWire.flatWide, 'regions': const <Object?>[]});
    expect(signal.horizontal, SizeClass.regular);
    expect(duoInnerDisplay(signal, signal.size), isFalse);
  });

  test('an inner reading still describing the cover window is not yet the inner display', () {
    final signal = DisplayWire.decode(DisplayWire.flatWide);
    expect(duoInnerDisplay(signal, coverSize), isFalse);
  });

  test('polish stays on the inner display in split or wide layouts', () {
    for (final (wire, expected) in [
      (DisplayWire.iphone, false),
      (DisplayWire.cover, false),
      (DisplayWire.flatWide, true),
      (DisplayWire.bookWide, true),
      (DisplayWire.flatTall, false),
      (DisplayWire.laptop, false),
      (DisplayWire.unsupported, false),
    ]) {
      final signal = DisplayWire.decode(wire);
      final layout = paneLayoutFor(
        PaneInputs(
          size: signal.size,
          padding: signal.padding,
          signal: signal,
          bodySize: 17,
          closedContentWidth: AppDuo.closedContentWidth,
        ),
      );
      expect(
        duoPolishEnabled(
          layout: layout,
          innerDisplay: duoInnerDisplay(signal, signal.size),
          regular: signal.horizontal == SizeClass.regular,
          window: signal.size,
        ),
        expected,
      );
    }
  });

  test('a regular wide window without a division record splits with no Duo polish', () {
    final signal = DisplayWire.decode({...DisplayWire.flatWide, 'regions': const <Object?>[]});
    final layout = paneLayoutFor(
      PaneInputs(
        size: signal.size,
        padding: signal.padding,
        signal: signal,
        bodySize: 17,
        closedContentWidth: AppDuo.closedContentWidth,
      ),
    );
    expect(layout.mode, PaneMode.split);
    expect(
      duoPolishEnabled(
        layout: layout,
        innerDisplay: duoInnerDisplay(signal, signal.size),
        regular: true,
        window: signal.size,
      ),
      isFalse,
    );
  });

  test('detail content clears either side column and keeps a leading aligned readable measure', () {
    for (final safe in [const EdgeInsets.only(right: 84), const EdgeInsets.only(left: 84)]) {
      final insets = duoDetailInsets(
        width: 1200,
        safe: safe,
        fold: EdgeInsets.zero,
        top: 16,
        bottom: 34,
      );
      expect(1200 - insets.horizontal, AppDuo.detailMeasure);
      expect(insets.left, safe.left + AppDuo.paneInset);
      expect(insets.right, greaterThanOrEqualTo(safe.right + AppDuo.paneInset));
      expect(insets.top, 16);
      expect(insets.bottom, 34);
    }
  });

  test('a narrow detail uses the available width without centering or crossing its safe edges', () {
    final insets = duoDetailInsets(
      width: 455,
      safe: const EdgeInsets.only(right: 84, top: 20),
      fold: EdgeInsets.zero,
      top: 16,
      bottom: 334,
    );
    expect(insets, const EdgeInsets.fromLTRB(24, 36, 108, 334));
    expect(455 - insets.horizontal, 323);
  });

  test('measured book pane edges already clear the division including its margins', () {
    for (final wire in [DisplayWire.flatWide, DisplayWire.bookWide]) {
      final signal = DisplayWire.decode(wire);
      final layout = paneLayoutFor(
        PaneInputs(
          size: signal.size,
          padding: signal.padding,
          signal: signal,
          bodySize: 17,
          closedContentWidth: AppDuo.closedContentWidth,
        ),
      );
      expect(duoFoldInsets(layout, PaneRole.leading), EdgeInsets.zero);
      expect(duoFoldInsets(layout, PaneRole.detail), EdgeInsets.zero);
      expect(layout.divider == null, wire == DisplayWire.bookWide);
      final divider = duoDividerRect(layout, signal.padding);
      if (wire == DisplayWire.bookWide) {
        expect(divider, isNull);
      } else {
        expect(divider!.top, signal.padding.top);
        expect(divider.bottom, signal.size.height);
      }
    }
  });

  test('seven day cells fit narrow and wide panes without negative gaps', () {
    for (final width in [0.0, 100.0, 290.0, 342.0, 392.0, 600.0]) {
      final metrics = duoWeekMetrics(width);
      expect(metrics.cell, inInclusiveRange(0, AppDuo.dayWidth));
      expect(metrics.gap, greaterThanOrEqualTo(0));
      expect(metrics.cell * 7 + metrics.gap * 6, closeTo(width, 0.0001));
    }
    expect(duoWeekMetrics(344), (cell: 44.0, gap: 6.0));
  });

  test('week cells grow before accessibility text collapses the split', () {
    for (final scale in [1.0, 1.2, 1.3, 1.6]) {
      final letter = 12 * 1.45 * scale;
      final number = 17 * 1.45 * scale;
      final height = duoDayHeight(letterLine: letter, numberLine: number);
      expect(height, greaterThanOrEqualTo(AppDuo.dayHeight));
      expect(height, greaterThanOrEqualTo(letter + 2 + number + AppDuo.dayDotClearance));
    }
  });

  PaneLayout layoutOf(Map<String, Object?> wire) {
    final signal = DisplayWire.decode(wire);
    return paneLayoutFor(
      PaneInputs(
        size: signal.size,
        padding: signal.padding,
        signal: signal,
        bodySize: 17,
        closedContentWidth: AppDuo.closedContentWidth,
      ),
    );
  }

  test('a split sheet takes its source pane and stays off the fold', () {
    for (final wire in [DisplayWire.flatWide, DisplayWire.bookWide]) {
      final layout = layoutOf(wire);
      final window = DisplayWire.decode(wire).size;
      for (final source in PaneRole.values) {
        final sheet = modalRegions(layout: layout, source: source, window: window).sheet;
        expect(sheet, source.paneIn(layout).rect);
        if (layout.fold != null) expect(sheet.overlaps(layout.fold!.rect), isFalse);
      }
    }
  });

  test('a split popup keeps to its source pane inside its safe edges and margins', () {
    for (final wire in [DisplayWire.flatWide, DisplayWire.bookWide]) {
      final layout = layoutOf(wire);
      final window = DisplayWire.decode(wire).size;
      for (final source in PaneRole.values) {
        final pane = source.paneIn(layout);
        final bounds = modalRegions(layout: layout, source: source, window: window).bounds;
        expect(bounds.left, pane.rect.left + pane.padding.left + AppSpacing.md);
        expect(bounds.right, pane.rect.right - pane.padding.right - AppSpacing.md);
        expect(bounds.top, pane.rect.top);
        expect(bounds.bottom, pane.rect.bottom);
        expect(bounds.overlaps(layout.fold?.rect ?? layout.divider!), isFalse);
        expect(bounds.overlaps(layout.sideColumn!.rect), isFalse);
      }
    }
  });

  test('a wide detail popup is not narrowed to the closed display width', () {
    final layout = layoutOf(DisplayWire.flatWide);
    final window = DisplayWire.decode(DisplayWire.flatWide).size;
    expect(
      modalRegions(layout: layout, source: PaneRole.detail, window: window).bounds.width,
      greaterThan(AppDuo.closedContentWidth),
    );
  });

  test('a split modal without a source keeps popups to the detail side', () {
    for (final wire in [DisplayWire.flatWide, DisplayWire.bookWide]) {
      final layout = layoutOf(wire);
      final window = DisplayWire.decode(wire).size;
      final regions = modalRegions(layout: layout, source: null, window: window);
      expect(regions.bounds, layout.modal);
      expect(regions.sheet, layout.fold == null ? Offset.zero & window : layout.modal);
      expect(
        modalRegions(
          layout: layout,
          source: PaneRole.leading,
          window: window,
        ).bounds.overlaps(layout.detail.rect),
        isFalse,
      );
    }
  });

  test('phone, cover, tall and unresolved modals keep the existing geometry from any source', () {
    for (final wire in [
      DisplayWire.iphone,
      DisplayWire.cover,
      DisplayWire.flatTall,
      DisplayWire.laptop,
      DisplayWire.unsupported,
    ]) {
      final layout = layoutOf(wire);
      final window = DisplayWire.decode(wire).size;
      for (final source in [null, ...PaneRole.values]) {
        final regions = modalRegions(layout: layout, source: source, window: window);
        expect(regions.bounds, layout.modal);
        expect(regions.sheet, layout.fold == null ? Offset.zero & window : layout.modal);
      }
    }
  });

  test('a day pill between two slots sits between their cells at whatever width the strip has', () {
    for (final width in [280.0, 344.0, 600.0]) {
      final from = duoDaySlot(slot: 2, width: width, height: 56);
      final to = duoDaySlot(slot: 3, width: width, height: 56);
      final half = duoDaySlot(slot: 2.5, width: width, height: 56);
      expect(half.left, closeTo((from.left + to.left) / 2, 0.001));
      expect(half.width, closeTo(from.width, 0.001));
      expect(to.left, closeTo(3 * (duoWeekMetrics(width).cell + duoWeekMetrics(width).gap), 0.001));
    }
  });

  test('the week spring reaches its destination without overshooting or reversing', () {
    const motion = AppMotion();
    var previous = 0.0;
    for (var i = 0; i <= 100; i++) {
      final value = motion.duoDayCurve.transform(i / 100);
      expect(value, inInclusiveRange(previous, 1));
      previous = value;
    }
    expect(previous, 1);
  });

  test('detail motion fades to completion before the rise and stays still under Reduce Motion', () {
    const motion = AppMotion();
    final start = duoDetailVisual(progress: 0, incoming: true, reduce: false, motion: motion);
    expect(start, (opacity: 0.0, rise: motion.duoDetailRise));
    final faded = duoDetailVisual(
      progress: motion.duoDetailFade.inMicroseconds / motion.duoDetailEnter.inMicroseconds,
      incoming: true,
      reduce: false,
      motion: motion,
    );
    expect(faded.opacity, 1);
    expect(faded.rise, greaterThan(0));
    expect(duoDetailVisual(progress: 1, incoming: true, reduce: false, motion: motion), (
      opacity: 1.0,
      rise: 0.0,
    ));
    for (final progress in [0.0, 0.25, 0.5, 1.0]) {
      expect(
        duoDetailVisual(progress: progress, incoming: true, reduce: true, motion: motion).rise,
        0,
      );
      expect(
        duoDetailVisual(progress: progress, incoming: false, reduce: false, motion: motion).rise,
        0,
      );
    }
  });

  test('fold clearance follows measured overlap during a pane reflow', () {
    final signal = DisplayWire.decode(DisplayWire.bookWide);
    final base = paneLayoutFor(
      PaneInputs(
        size: signal.size,
        padding: signal.padding,
        signal: signal,
        bodySize: 17,
        closedContentWidth: AppDuo.closedContentWidth,
      ),
    );
    final fold = base.fold!;
    final layout = PaneLayout(
      mode: PaneMode.split,
      leading: Pane(
        rect: Rect.fromLTRB(0, 0, fold.rect.left + 37, signal.size.height),
        padding: EdgeInsets.zero,
      ),
      detail: Pane(
        rect: Rect.fromLTRB(fold.rect.right - 19, 0, signal.size.width, signal.size.height),
        padding: EdgeInsets.zero,
      ),
      fold: fold,
      recorder: base.recorder,
      modal: base.modal,
    );
    expect(duoFoldInsets(layout, PaneRole.leading).right, 37);
    expect(duoFoldInsets(layout, PaneRole.detail).left, 19);
    expect(duoFoldInsets(layout, null), EdgeInsets.zero);
  });

  test('the same inner entry keeps its detail identity through selection and display changes', () {
    final first = Uri.parse('/entry/a');
    final selected = Uri.parse('/entry/a?selection=1');
    final identity = duoDetailIdentity(
      inner: true,
      entryId: 'a',
      location: selected,
      previousEntryId: 'a',
      previousLocation: first,
      previousIdentity: first,
    );
    expect(identity, same(first));
    expect(
      duoDetailIdentity(
        inner: false,
        entryId: 'a',
        location: selected,
        previousEntryId: 'a',
        previousLocation: selected,
        previousIdentity: identity,
      ),
      same(first),
    );
    final next = Uri.parse('/entry/b');
    expect(
      duoDetailIdentity(
        inner: true,
        entryId: 'b',
        location: next,
        previousEntryId: 'a',
        previousLocation: selected,
        previousIdentity: first,
      ),
      same(next),
    );
    expect(
      duoDetailIdentity(
        inner: false,
        entryId: 'a',
        location: selected,
        previousEntryId: 'a',
        previousLocation: first,
        previousIdentity: first,
      ),
      same(selected),
    );
  });
}

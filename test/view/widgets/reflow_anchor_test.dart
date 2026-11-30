import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/view/widgets/reflow_anchor.dart';

import '../../support/fake_reflow_text.dart';

FakeReflowText wrapped({required int length, required int perLine, required double height}) =>
    FakeReflowText([
      for (var start = 0; start < length; start += perLine)
        (
          start: start,
          end: start + perLine < length ? start + perLine : length,
          top: start ~/ perLine * height,
          height: height,
        ),
    ]);

void main() {
  const narrow = FakeReflowText([
    (start: 0, end: 10, top: 0, height: 20),
    (start: 10, end: 20, top: 20, height: 20),
    (start: 20, end: 30, top: 40, height: 20),
    (start: 30, end: 40, top: 60, height: 20),
  ]);
  const wide = FakeReflowText([
    (start: 0, end: 20, top: 0, height: 24),
    (start: 20, end: 40, top: 24, height: 24),
  ]);

  test('a partly hidden line keeps its character and hidden fraction after widening', () {
    final anchor = anchorAt(narrow, 45)!;
    expect(anchor, (character: 20, fraction: 0.25));
    expect(offsetFor(wide, anchor), 30);
  });

  test('narrowing restores the line containing the old first character', () {
    final anchor = anchorAt(wide, 36)!;
    expect(offsetFor(narrow, anchor), 50);
  });

  test('a character exactly on a line boundary belongs to the following line', () {
    expect(offsetFor(narrow, (character: 20, fraction: 0)), 40);
    expect(anchorAt(narrow, 20), (character: 10, fraction: 0.0));
  });

  test('a reading line outside the prose leaves the scroll alone', () {
    expect(anchorAt(narrow, -1), isNull);
    expect(anchorAt(narrow, 80), isNull);
    expect(anchorAt(const FakeReflowText([]), 0), isNull);
  });

  test('a shortened document restores within its final line', () {
    expect(offsetFor(wide, (character: 80, fraction: 0.5)), 36);
  });

  test('a blank line between paragraphs remains the reading anchor', () {
    const lines = FakeReflowText([
      (start: 0, end: 9, top: 0, height: 20),
      (start: 10, end: 10, top: 20, height: 20),
      (start: 11, end: 20, top: 40, height: 20),
    ]);
    expect(offsetFor(lines, anchorAt(lines, 25)!), 25);
  });

  test('an unchanged width returns the original reading position', () {
    for (final top in [0.0, 19.0, 20.0, 37.5, 79.0]) {
      expect(offsetFor(narrow, anchorAt(narrow, top)!), top);
    }
  });

  test('stale frames keep the original anchor until one settled restore', () {
    final original = anchorAt(narrow, 45)!;
    ReadingAnchor? pending = original;
    final jumps = <double>[];
    for (final settled in [false, false, true, true]) {
      final decision = reflowAnchorFor(supported: true, settled: settled, pending: pending);
      pending = decision.pending;
      if (!settled) expect(pending, original);
      final anchor = decision.restore;
      if (anchor != null) jumps.add(offsetFor(wide, anchor));
    }
    expect(jumps, [30]);
    expect(pending, isNull);
  });

  test('a settled layout without a width change never jumps', () {
    final decision = reflowAnchorFor(supported: true, settled: true, pending: null);
    expect(decision.pending, isNull);
    expect(decision.restore, isNull);
  });

  test('a regular iPhone never jumps with supported or unsupported display signals', () {
    for (final supported in [false, true]) {
      for (final settled in [false, true]) {
        final decision = reflowAnchorFor(supported: supported, settled: settled, pending: null);
        expect(decision.pending, isNull);
        expect(decision.restore, isNull);
      }
    }
  });

  test('an unsupported display discards any pending anchor without jumping', () {
    for (final settled in [false, true]) {
      for (final pending in [null, anchorAt(narrow, 45)]) {
        final decision = reflowAnchorFor(supported: false, settled: settled, pending: pending);
        expect(decision.pending, isNull);
        expect(decision.restore, isNull);
      }
    }
  });

  test('every layout records its width, so a change with nothing read never sticks', () {
    final missed = reflowLayoutFor(
      enabled: true,
      laidOutWidth: 560,
      width: 470,
      captured: null,
      pending: null,
    );
    expect(missed, (width: 470.0, pending: null));
    final back = reflowLayoutFor(
      enabled: true,
      laidOutWidth: missed.width,
      width: 560,
      captured: (character: 40, fraction: 0.5),
      pending: missed.pending,
    );
    expect(back, (width: 560.0, pending: (character: 40, fraction: 0.5)));
  });

  test('a reading is only taken up by a width change', () {
    for (final laidOutWidth in [null, 560.0]) {
      final layout = reflowLayoutFor(
        enabled: true,
        laidOutWidth: laidOutWidth,
        width: 560,
        captured: (character: 40, fraction: 0.5),
        pending: null,
      );
      expect(layout.pending, isNull);
    }
  });

  test('a reading waiting through an unsettled width keeps the place it was read from', () {
    const first = (character: 120, fraction: 0.25);
    final unsettled = reflowLayoutFor(
      enabled: true,
      laidOutWidth: 560,
      width: 466,
      captured: first,
      pending: null,
    );
    final kept = reflowAnchorFor(supported: true, settled: false, pending: unsettled.pending);
    final settled = reflowLayoutFor(
      enabled: true,
      laidOutWidth: unsettled.width,
      width: 382,
      captured: (character: 300, fraction: 0),
      pending: kept.pending,
    );
    expect(settled.pending, first);
    expect(
      reflowAnchorFor(supported: true, settled: true, pending: settled.pending).restore,
      first,
    );
  });

  test('without Duo support nothing waits for a restore', () {
    final layout = reflowLayoutFor(
      enabled: false,
      laidOutWidth: 560,
      width: 382,
      captured: (character: 40, fraction: 0.5),
      pending: (character: 10, fraction: 0),
    );
    expect(layout.pending, isNull);
  });

  test('a restore past the end of a shorter document stops at its last scroll offset', () {
    expect(
      reflowScrollOffset(
        paragraphTop: 300,
        offset: 2000,
        readingInset: 100,
        minScrollExtent: 0,
        maxScrollExtent: 900,
      ),
      900,
    );
    expect(
      reflowScrollOffset(
        paragraphTop: 40,
        offset: 10,
        readingInset: 100,
        minScrollExtent: 0,
        maxScrollExtent: 900,
      ),
      0,
    );
    expect(
      reflowScrollOffset(
        paragraphTop: 300,
        offset: 50,
        readingInset: 100,
        minScrollExtent: 0,
        maxScrollExtent: -20,
      ),
      0,
    );
  });

  test('a cover round trip from the split detail keeps each hop on the words it left', () {
    const length = 6000;
    const paragraphTop = 320.0;
    const readingInset = 96.0;
    const viewport = 600.0;
    const bottom = 120.0;
    final layouts = {
      'inner': wrapped(length: length, perLine: 56, height: 27.55),
      'folded': wrapped(length: length, perLine: 47, height: 27.55),
      'cover': wrapped(length: length, perLine: 42, height: 24.65),
    };
    double maxOf(FakeReflowText text) => paragraphTop + text.height + bottom - viewport;

    var pixels = 900.0;
    var shown = layouts['inner']!;
    final start = shown.lineStartAt(pixels + readingInset - paragraphTop);
    double? width = 560;
    ReadingAnchor? pending;
    for (final (name, nextWidth) in [
      ('folded', 470.0),
      ('inner', 560.0),
      ('cover', 382.0),
      ('inner', 560.0),
    ]) {
      final captured = anchorAt(shown, pixels + readingInset - paragraphTop)!;
      final layout = reflowLayoutFor(
        enabled: true,
        laidOutWidth: width,
        width: nextWidth,
        captured: captured,
        pending: pending,
      );
      width = layout.width;
      final restore = reflowAnchorFor(supported: true, settled: true, pending: layout.pending);
      pending = restore.pending;
      shown = layouts[name]!;
      pixels = reflowScrollOffset(
        paragraphTop: paragraphTop,
        offset: offsetFor(shown, restore.restore!),
        readingInset: readingInset,
        minScrollExtent: 0,
        maxScrollExtent: maxOf(shown),
      );
      expect(pixels, inInclusiveRange(0, maxOf(shown)), reason: name);
      final line = shown.lineOf(captured.character);
      expect(
        pixels + readingInset - paragraphTop,
        inInclusiveRange(line.top, line.top + line.height),
        reason: name,
      );
    }
    expect(pending, isNull);
    expect(
      shown.lineStartAt(pixels + readingInset - paragraphTop),
      inInclusiveRange(start - 56 * 2, start),
    );
  });
}

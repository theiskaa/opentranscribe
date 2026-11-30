import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/view/layouts/home/components/section_tracker.dart';

void main() {
  group('viewedDayAt', () {
    final jul23 = DateTime(2026, 7, 23);
    final jul22 = DateTime(2026, 7, 22);
    final jul20 = DateTime(2026, 7, 20);
    final sortedStarts = [(203.0, jul23), (600.0, jul22), (1100.0, jul20)];
    const line = 190.0;

    test('no sections is always today', () {
      expect(viewedDayAt(500, line, const [], null), isNull);
    });

    test('home is today, and so is an overscroll past it', () {
      expect(viewedDayAt(0, line, sortedStarts, null), isNull);
      expect(viewedDayAt(-30, line, sortedStarts, jul23), isNull);
    });

    test('the home boundary is held from both sides', () {
      // Coming from today the first label must clear the deadband to take the
      // bar, so a nudge of a few pixels cannot hand it over.
      expect(viewedDayAt(12, line, sortedStarts, null), isNull);
      expect(viewedDayAt(13, line, sortedStarts, null), jul23);
      // Coming back, the day keeps it until the list is actually at rest, so
      // the same few pixels cannot hand it back.
      expect(viewedDayAt(1, line, sortedStarts, jul23), jul23);
      expect(viewedDayAt(0, line, sortedStarts, jul23), isNull);
    });

    test('a day takes the title the moment its label reaches the line', () {
      // jul23's label starts at 203, so it lands on the line at offset 13.
      expect(viewedDayAt(12.9, line, sortedStarts, null), isNull);
      expect(viewedDayAt(13, line, sortedStarts, null), jul23);
      // jul22 starts at 600: it lands at 410.
      expect(viewedDayAt(409, line, sortedStarts, jul23), jul23);
      expect(viewedDayAt(410, line, sortedStarts, jul23), jul22);
    });

    test('a day parked on the line answers from geometry alone', () {
      // What a calendar tap does: offset = start - line. No holder hint needed,
      // so the tapped day cannot flip back on arrival.
      expect(viewedDayAt(410, line, sortedStarts, null), jul22);
      expect(viewedDayAt(910, line, sortedStarts, null), jul20);
    });

    test('the holder keeps the title until its label falls a deadband back', () {
      expect(viewedDayAt(398, line, sortedStarts, jul22), jul22);
      expect(viewedDayAt(397, line, sortedStarts, jul22), jul23);
      // The hold is what the deadband buys: geometry alone gives the day above.
      expect(viewedDayAt(398, line, sortedStarts, null), jul23);
    });

    test('a wider deadband widens the hold window', () {
      expect(viewedDayAt(360, line, sortedStarts, jul22, deadband: 50), jul22);
      expect(viewedDayAt(359, line, sortedStarts, jul22, deadband: 50), jul23);
    });

    test('deep offsets stay on the last section', () {
      expect(viewedDayAt(5000, line, sortedStarts, null), jul20);
    });
  });

  group('scrollStartOf', () {
    RenderConstrainedBox row() =>
        RenderConstrainedBox(additionalConstraints: const BoxConstraints.tightFor(height: 100));

    const constraints = SliverConstraints(
      axisDirection: AxisDirection.down,
      growthDirection: GrowthDirection.forward,
      userScrollDirection: ScrollDirection.idle,
      scrollOffset: 0,
      precedingScrollExtent: 40,
      overlap: 0,
      remainingPaintExtent: 150,
      crossAxisExtent: 300,
      crossAxisDirection: AxisDirection.right,
      viewportMainAxisExtent: 150,
      remainingCacheExtent: 10000,
      cacheOrigin: 0,
    );

    test('labels past the viewport in a sliver group keep their own starts, not the paint end', () {
      final rows = [for (var i = 0; i < 6; i++) row()];
      final group = RenderSliverMainAxisGroup();
      for (final box in rows) {
        group.add(RenderSliverToBoxAdapter(child: box));
      }
      group.layout(constraints, parentUsesSize: true);

      expect([for (final box in rows) scrollStartOf(box)], [40, 140, 240, 340, 440, 540]);
    });

    test('a label inside a row adds its offset within the row to the row\'s start', () {
      final label = row();
      final group = RenderSliverMainAxisGroup()
        ..add(RenderSliverToBoxAdapter(child: row()))
        ..add(
          RenderSliverToBoxAdapter(
            child: RenderPadding(padding: const EdgeInsets.only(top: 12), child: label),
          ),
        );
      group.layout(constraints, parentUsesSize: true);

      expect(scrollStartOf(label), 152);
    });

    test('a box outside any scroll view has no start', () {
      final box = row()..layout(const BoxConstraints());

      expect(scrollStartOf(box), isNull);
    });
  });
}

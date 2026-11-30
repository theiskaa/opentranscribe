import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where the reading line sits in the journal, by day rather than by pixel,
/// so a relayout that moves every pixel can put it back. [day] owns the line,
/// null above the first label; [into] is how far the line has passed that
/// day's label; [share] is that distance as a part of the day's section, null
/// for the last day, whose section has no end.
typedef JournalPlace = ({DateTime? day, double into, double? share});

/// The place of the reading [line] at [offset], against [starts] sorted
/// ascending (see `viewedDayAt`), anchored on the [viewed] day the title
/// shows so the title survives with it.
JournalPlace journalPlaceAt({
  required double offset,
  required double line,
  required List<(double, DateTime)> starts,
  required DateTime? viewed,
}) {
  final index = viewed == null ? -1 : starts.indexWhere((start) => start.$2 == viewed);
  if (index < 0) return (day: null, into: offset, share: null);
  final start = starts[index].$1;
  final into = offset + line - start;
  final span = index + 1 < starts.length ? starts[index + 1].$1 - start : 0.0;
  return (day: viewed, into: into, share: span > 0 ? into / span : null);
}

/// The offset that puts [place] back on the reading [line] against the new
/// [starts]: the same share of its day's section, or the same distance past
/// the last label, or the same offset above the first one. Null when the day
/// is gone.
double? journalOffsetFor(
  JournalPlace place, {
  required double line,
  required List<(double, DateTime)> starts,
}) {
  final day = place.day;
  if (day == null) {
    final first = starts.isEmpty ? null : starts.first.$1;
    return first == null ? place.into : math.min(place.into, math.max(0.0, first - line));
  }
  final index = starts.indexWhere((start) => start.$2 == day);
  if (index < 0) return null;
  final start = starts[index].$1;
  final share = place.share;
  final into = share != null && index + 1 < starts.length
      ? share * (starts[index + 1].$1 - start)
      : place.into;
  return math.max(0.0, start + into - line);
}

/// The journal's controller. While [restore] is set, the next position to lay
/// out content asks it for an offset from inside that layout and takes it
/// before anything paints, so a remounted list never shows a frame at its top.
class JournalScrollController extends ScrollController {
  /// Answers the offset for a layout scrolled to the given pixels, or null to
  /// keep them; spent by the first layout that asks.
  double? Function(double pixels)? restore;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _RestoringScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _RestoringScrollPosition extends ScrollPositionWithSingleContext {
  _RestoringScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  final JournalScrollController controller;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final restore = controller.restore;
    if (restore != null) {
      controller.restore = null;
      final target = restore(pixels)?.clamp(minScrollExtent, maxScrollExtent);
      // Corrected, not jumped: a jump would notify the list as a scroll and
      // close a swiped row.
      if (target != null && (target - pixels).abs() > Tolerance.defaultTolerance.distance) {
        correctPixels(target);
        return false;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}

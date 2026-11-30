import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';

/// How long the panes may keep the last settled display while a reading
/// catches up with a resized window: the native suspect recheck (0.5 s) and
/// its delivery.
const displayHoldLimit = Duration(milliseconds: 750);

/// How long a launch keeps its splash up waiting for the first settled reading.
const displayLaunchWait = Duration(milliseconds: 300);

/// A display signal with the window geometry the panes lay it out on.
@immutable
final class DisplayFrame {
  const DisplayFrame({
    required this.signal,
    required this.size,
    required this.padding,
    required this.viewPadding,
  });

  final DisplaySignal signal;
  final Size size;
  final EdgeInsets padding;
  final EdgeInsets viewPadding;

  /// Whether [signal] describes this window.
  bool get settled => displaySignalDescribes(signal, size);

  /// Settled on the Duo's inner display ([duoInnerDisplay]).
  bool get innerDisplay => duoInnerDisplay(signal, size);

  /// Settled on the Duo's cover: the closed device's window.
  bool get cover => settled && closedContentWidthOf(signal) != null;

  /// Settled on either Duo display. Only these hold, so an iPhone never shows
  /// a frame laid out for another size.
  bool get duo => innerDisplay || cover;

  @override
  bool operator ==(Object other) =>
      other is DisplayFrame &&
      other.signal == signal &&
      other.size == size &&
      other.padding == padding &&
      other.viewPadding == viewPadding;

  @override
  int get hashCode => Object.hash(signal, size, padding, viewPadding);
}

/// Whether [live] is a supported reading that has not caught up with its
/// window, after [held], the last settled frame, was on a Duo display. A
/// window that shrank (folding to the cover) never holds: the held panes
/// would lay out past its edges and be read there.
bool displayHolds({required DisplayFrame live, required DisplayFrame? held}) =>
    live.signal.supported &&
    !live.settled &&
    held != null &&
    held.duo &&
    live.size.width * live.size.height >= held.size.width * held.size.height;

/// The frame the panes lay out: [held] while [displayHolds] and the hold has
/// not [expired], so a display change never shows the single column laid
/// out between the window's new size and the reading that describes it;
/// [live] otherwise, which past the limit is that single column.
DisplayFrame displayFrameFor({
  required DisplayFrame live,
  required DisplayFrame? held,
  required bool expired,
}) => !expired && displayHolds(live: live, held: held) ? held! : live;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/utils/display_hold.dart';

import '../../support/display_fixtures.dart';
import '../../support/fake_display_channels.dart';

DisplayFrame frameOf(Map<String, Object?> wire, {Size? size, EdgeInsets? padding}) {
  final signal = DisplayWire.decode(wire);
  return DisplayFrame(
    signal: signal,
    size: size ?? signal.size,
    padding: padding ?? signal.padding,
    viewPadding: padding ?? signal.padding,
  );
}

void main() {
  test('only a settled reading on either Duo display counts as a Duo frame', () {
    for (final (wire, expected) in [
      (DisplayWire.cover, true),
      (DisplayWire.flatWide, true),
      (DisplayWire.bookWide, true),
      (DisplayWire.flatTall, true),
      (DisplayWire.laptop, true),
      (DisplayWire.iphone, false),
      (DisplayWire.unsupported, false),
    ]) {
      expect(frameOf(wire).duo, expected, reason: '$wire');
    }
    expect(frameOf(DisplayWire.flatWide, size: coverSize).duo, isFalse);
  });

  test('a settled frame is the cover or the inner display, never both, and a phone is neither', () {
    for (final (wire, inner, cover) in [
      (DisplayWire.cover, false, true),
      (DisplayWire.flatWide, true, false),
      (DisplayWire.flatTall, true, false),
      (DisplayWire.iphone, false, false),
    ]) {
      expect(frameOf(wire).innerDisplay, inner, reason: '$wire');
      expect(frameOf(wire).cover, cover, reason: '$wire');
    }
    expect(frameOf(DisplayWire.cover, size: wideSize).cover, isFalse);
  });

  test('opening keeps the cover laid out until the inner reading describes the window', () {
    final cover = frameOf(DisplayWire.cover);
    final waiting = frameOf(DisplayWire.cover, size: wideSize, padding: widePadding);

    expect(displayFrameFor(live: waiting, held: cover, expired: false), cover);
    final inner = frameOf(DisplayWire.flatWide);
    expect(displayFrameFor(live: inner, held: cover, expired: false), inner);
  });

  test('closing lays the cover window out at once, never the inner display inside it', () {
    for (final wire in [DisplayWire.bookWide, DisplayWire.flatWide, DisplayWire.flatTall]) {
      final inner = frameOf(wire);
      final waiting = frameOf(wire, size: coverSize, padding: coverPadding);

      expect(
        displayHolds(live: waiting, held: inner),
        isFalse,
        reason: '$wire',
      );
      expect(displayFrameFor(live: waiting, held: inner, expired: false), waiting);
    }
  });

  test('a Split View narrowing the inner display lays the narrower window out at once', () {
    final inner = frameOf(DisplayWire.flatWide);
    final waiting = frameOf(DisplayWire.flatWide, size: Size(splitHalfWidth, wideSize.height));

    expect(displayHolds(live: waiting, held: inner), isFalse);
  });

  test('a rotation on the inner display holds the pose it left', () {
    final wide = frameOf(DisplayWire.flatWide);
    final waiting = frameOf(DisplayWire.flatWide, size: tallSize, padding: tallPadding);

    expect(displayFrameFor(live: waiting, held: wide, expired: false), wide);
    final tall = frameOf(DisplayWire.flatTall);
    final back = frameOf(DisplayWire.flatTall, size: wideSize, padding: widePadding);
    expect(displayFrameFor(live: back, held: tall, expired: false), tall);
  });

  test('a reading that lands before the window resizes holds the frame on screen', () {
    final cover = frameOf(DisplayWire.cover);
    final early = frameOf(DisplayWire.flatWide, size: coverSize, padding: coverPadding);

    expect(displayFrameFor(live: early, held: cover, expired: false), cover);
  });

  test('a hold past its limit gives way to the window as it is', () {
    final cover = frameOf(DisplayWire.cover);
    final waiting = frameOf(DisplayWire.cover, size: wideSize, padding: widePadding);

    expect(displayFrameFor(live: waiting, held: cover, expired: true), waiting);
  });

  test('an iPhone never holds, so it lays out every size at once as on main', () {
    final portrait = frameOf(DisplayWire.iphone);
    final resized = frameOf(DisplayWire.iphone, size: const Size(852, 393));

    expect(displayHolds(live: resized, held: portrait), isFalse);
    expect(displayFrameFor(live: resized, held: portrait, expired: false), resized);
  });

  test('a launch with nothing settled yet, or a reading without regions, never holds', () {
    final cover = frameOf(DisplayWire.cover);
    final waiting = frameOf(DisplayWire.cover, size: wideSize, padding: widePadding);
    expect(displayHolds(live: waiting, held: null), isFalse);

    for (final signal in [DisplaySignal.unknown, DisplaySignal.unsupported]) {
      final live = DisplayFrame(
        signal: signal,
        size: wideSize,
        padding: widePadding,
        viewPadding: widePadding,
      );
      expect(displayHolds(live: live, held: cover), isFalse);
    }
  });
}

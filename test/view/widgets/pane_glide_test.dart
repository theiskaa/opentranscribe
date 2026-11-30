import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/app_motion.dart';
import 'package:opentranscribe/core/theming/type_scale.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';
import 'package:opentranscribe/view/widgets/pane_glide.dart';

import '../../support/display_fixtures.dart';
import '../../support/fake_display_channels.dart';

PaneLayout layout(
  Map<String, Object?> wire, {
  double width = AppDuo.closedContentWidth,
  double? bodySize,
}) {
  final signal = DisplayWire.decode(wire);
  return paneLayoutFor(
    PaneInputs(
      size: signal.size,
      padding: signal.padding,
      signal: signal,
      bodySize: bodySize ?? AppType.body.fontSize!,
      closedContentWidth: width,
    ),
  );
}

Map<String, Object?> mirroredWide({required bool folded}) => DisplayWire.signal(
  width: wideSize.width,
  height: wideSize.height,
  horizontal: 'regular',
  insets: DisplayWire.insetsOf(mirroredPadding),
  barSide: 'left',
  regions: [
    DisplayWire.region(
      'division',
      wideSize.width - foldStart - foldDepth,
      0,
      foldDepth,
      wideSize.height,
      active: folded,
    ),
  ],
);

const mirroredPadding = EdgeInsets.only(left: 84, bottom: 34);

PaneReflow reflowOf(PaneLayout layout) => PaneReflow.fromLayout(
  layout,
  window: layout.leading.rect.expandToInclude(layout.detail.rect).size,
  padding: EdgeInsets.zero,
);

typedef GlideFrame = ({Rect frame, Rect content, Pane target, GlideClip clip});

List<GlideFrame> paneGlideFrames({
  required PaneLayout from,
  required PaneLayout to,
  required Pane Function(PaneLayout layout) pane,
  required Alignment alignment,
  required EdgeInsets padding,
}) => [
  for (var step = 0; step <= 120; step++)
    () {
      final frame = pane(interpolatePanes(from, to, step / 120)).rect;
      final target = pane(to);
      final content = alignment.inscribe(target.rect.size, frame);
      return (
        frame: frame,
        content: content,
        target: target,
        clip: glideClip(
          frame: frame,
          content: content,
          safe: paneInsets(padding, frame, wideSize),
          fade: AppDuo.glideFade,
        ),
      );
    }(),
];

bool glides(
  PaneLayout from,
  PaneLayout to, {
  bool supported = true,
  bool previouslySettled = true,
  bool settled = true,
  bool cover = false,
  bool reduceMotion = false,
}) => paneGlides(
  previous: from,
  next: to,
  supported: supported,
  previouslySettled: previouslySettled,
  settled: settled,
  cover: cover,
  reduceMotion: reduceMotion,
);

void main() {
  final flat = layout(DisplayWire.flatWide);
  final wider = layout(DisplayWire.flatWide, width: 390);

  test('remembered cover widths do not disturb compact navigation while settled', () {
    expect(glides(flat, wider), isTrue);
    final middle = interpolatePanes(flat, wider, 0.5);
    expect(middle.leading.rect.right, 280);
    expect(middle.detail.rect.left, 281);
    expect(middle.mode, PaneMode.split);
    expect(middle.modal, wider.modal);
  });

  test('mode flips and recorder arrangement flips swap without travel', () {
    final cover = layout(DisplayWire.cover);
    final tall = layout(DisplayWire.flatTall);
    expect(glides(flat, cover), isFalse);
    expect(glides(cover, flat), isFalse);
    expect(glides(tall, flat), isFalse);
    expect(glides(flat, tall), isFalse);
  });

  test('a stale frame and its first settled replacement never glide', () {
    expect(glides(flat, wider, settled: false), isFalse);
    expect(glides(flat, wider, previouslySettled: false), isFalse);
  });

  test('Reduce Motion and the cover always swap frames without travel', () {
    expect(glides(flat, wider, reduceMotion: true), isFalse);
    expect(glides(flat, wider, cover: true), isFalse);
    expect(glides(flat, wider, supported: false), isFalse);
  });

  test('a regular supported iPhone never gains pane motion', () {
    final phone = layout(DisplayWire.iphone);
    expect(glides(phone, phone), isFalse);
    expect(glides(flat, phone), isFalse);
  });

  test('a settled cover never gains pane motion', () {
    final cover = layout(DisplayWire.cover);
    expect(glides(cover, cover, cover: true), isFalse);
    expect(glides(flat, cover, cover: true), isFalse);
  });

  test(
    'folding glides off the fold the content already sits on, while turning between folds swaps',
    () {
      final book = layout(DisplayWire.bookWide);
      final laptop = layout(DisplayWire.laptop);
      expect(glides(flat, book), isTrue);
      expect(glides(flat, book, settled: false), isFalse);
      expect(glides(flat, book, reduceMotion: true), isFalse);
      expect(glides(book, flat), isTrue);
      expect(glides(book, laptop), isFalse);
      expect(glides(laptop, book), isFalse);
    },
  );

  test('unfolding glides continuously from the currently visible panes', () {
    final book = layout(DisplayWire.bookWide);
    expect(glides(book, flat), isTrue);
    final first = interpolatePanes(book, flat, 0);
    final middle = interpolatePanes(book, flat, 0.5);
    final last = interpolatePanes(book, flat, 1);
    expect(first, book);
    expect(last, flat);
    expect(middle.leading.rect, Rect.lerp(book.leading.rect, flat.leading.rect, 0.5));
    expect(middle.detail.rect, Rect.lerp(book.detail.rect, flat.detail.rect, 0.5));
    expect(middle.fold, isNull);
    expect(glides(book, flat, reduceMotion: true), isFalse);
    expect(glides(book, flat, settled: false), isFalse);
  });

  test('the centered recorder unfolds from its visible panel instead of the pane union', () {
    final book = reflowOf(layout(DisplayWire.bookWide));
    final open = reflowOf(flat);
    var previous = book.recorderRegion;
    for (var frame = 0; frame <= 120; frame++) {
      final current = interpolateReflow(book, open, frame / 120);
      expect(
        current.recorderRegion,
        Rect.lerp(book.recorderRegion, open.recorderRegion, frame / 120),
      );
      expect(current.recorderRegion.width, greaterThanOrEqualTo(previous.width));
      expect(
        (current.recorderRegion.center - open.recorderRegion.center).distance,
        lessThanOrEqualTo((previous.center - open.recorderRegion.center).distance),
      );
      previous = current.recorderRegion;
    }
    expect(interpolateReflow(book, open, 0).recorderRegion, book.recorderRegion);
    expect(interpolateReflow(book, open, 1).recorderRegion, open.recorderRegion);
  });

  test('an interrupted reflow keeps the displayed recorder rectangle as its next origin', () {
    final book = reflowOf(layout(DisplayWire.bookWide));
    final open = reflowOf(flat);
    final displayed = interpolateReflow(book, open, 0.37);
    final replacement = reflowOf(wider);
    final retargeted = interpolateReflow(displayed, replacement, 0);
    expect(retargeted.recorderRegion, displayed.recorderRegion);
    expect(retargeted.layout, displayed.layout);
    expect(displayed.recorderRegion, isNot(centeredRecorderRegion(displayed.layout)));
    expect(interpolateReflow(displayed, replacement, 1).recorderRegion, replacement.recorderRegion);
  });

  test('sheet regions carry the real safe insets through reflow and interruption', () {
    final folded = DisplayWire.decode(DisplayWire.laptop);
    final open = DisplayWire.decode(DisplayWire.flatTall);
    final from = PaneReflow.fromLayout(
      layout(DisplayWire.laptop),
      window: folded.size,
      padding: folded.padding,
    );
    final to = PaneReflow.fromLayout(
      layout(DisplayWire.flatTall),
      window: open.size,
      padding: open.padding,
    );
    for (final source in <PaneRole?>[null, ...PaneRole.values]) {
      final start = from.sheetFor(source);
      final end = to.sheetFor(source);
      expect(start.padding, EdgeInsets.only(bottom: folded.padding.bottom));
      expect(end.padding, open.padding);
      final displayed = interpolateReflow(from, to, 0.5);
      expect(displayed.sheetFor(source), (
        region: Rect.lerp(start.region, end.region, 0.5)!,
        padding: EdgeInsets.lerp(start.padding, end.padding, 0.5)!,
      ));
      expect(interpolateReflow(displayed, to, 0).sheetFor(source), displayed.sheetFor(source));
    }
  });

  test('an unchanged target cannot keep moving after motion or geometry becomes unsafe', () {
    expect(glides(flat, flat), isTrue);
    expect(glides(flat, flat, reduceMotion: true), isFalse);
    expect(glides(flat, flat, settled: false), isFalse);
    expect(glides(flat, flat, supported: false), isFalse);
    expect(glides(flat, flat, cover: true), isFalse);
  });

  test('interpolation preserves the endpoints and the recorder blocks', () {
    expect(interpolatePanes(flat, wider, 0), same(flat));
    expect(interpolatePanes(flat, wider, 1), same(wider));
    expect(interpolatePanes(flat, wider, 0).leading, flat.leading);
    expect(interpolatePanes(flat, wider, 0).detail, flat.detail);
    expect(interpolatePanes(flat, wider, 1), wider);
    expect(interpolatePanes(flat, wider, 0.5).recorder, flat.recorder);
    expect(interpolatePanes(flat, wider, 0.5).leading.padding, const EdgeInsets.only(bottom: 34));
  });

  test('at large text unfolding glides just as folding does', () {
    final book = layout(DisplayWire.bookWide, bodySize: AppType.largeTextBody);
    final open = layout(DisplayWire.flatWide, bodySize: AppType.largeTextBody);
    expect(book.mode, PaneMode.single);
    expect(open.recorder.arrangement, RecorderArrangement.column);
    expect(glides(open, book), isTrue);
    expect(glides(book, open), isTrue);
  });

  test('a divider only one end has rides the leading edge instead of sweeping from the origin', () {
    final book = layout(DisplayWire.bookWide);
    expect(book.divider, isNull);
    expect(flat.divider, isNotNull);
    for (final from in [book, flat]) {
      final to = identical(from, book) ? flat : book;
      for (var frame = 1; frame < 120; frame++) {
        final shown = interpolatePanes(from, to, frame / 120);
        expect(shown.divider!.left, shown.leading.rect.right);
        expect(shown.divider!.width, flat.divider!.width);
        expect(shown.divider!.top, flat.divider!.top);
        expect(shown.divider!.height, flat.divider!.height);
      }
    }
    expect(interpolatePanes(book, flat, 1).divider, flat.divider);
    expect(interpolatePanes(flat, book, 1).divider, isNull);
  });

  test('a retarget the same way keeps the panes moving at the speed they had', () {
    final from = reflowOf(flat);
    final to = reflowOf(layout(DisplayWire.bookWide));
    final shown = interpolateReflow(from, to, 0.5);
    expect(
      glideRetargetSpeed(previousFrom: from, previousTo: to, shown: shown, next: to, speed: 3),
      closeTo(6, 1e-9),
    );
  });

  test('a retarget that turns back starts against its new travel', () {
    final from = reflowOf(flat);
    final to = reflowOf(layout(DisplayWire.bookWide));
    final shown = interpolateReflow(from, to, 0.5);
    expect(
      glideRetargetSpeed(previousFrom: from, previousTo: to, shown: shown, next: from, speed: 3),
      closeTo(-6, 1e-9),
    );
  });

  test('a glide from rest, or toward where the panes already are, starts still', () {
    final from = reflowOf(flat);
    final to = reflowOf(layout(DisplayWire.bookWide));
    final shown = interpolateReflow(from, to, 0.5);
    expect(
      glideRetargetSpeed(previousFrom: from, previousTo: to, shown: shown, next: to, speed: 0),
      0,
    );
    expect(
      glideRetargetSpeed(previousFrom: from, previousTo: to, shown: shown, next: shown, speed: 3),
      0,
    );
  });

  test('a carried curve leaves at the carried slope and lands where its base lands', () {
    const base = Cubic(0.2, 0, 0, 1);
    final carried = glideCurveFrom(base, 2);
    expect(curveSlope(carried, 0), closeTo(2, 0.3));
    expect(carried.transform(0), 0);
    expect(carried.transform(1), 1);
    expect(identical(glideCurveFrom(base, 0), base), isTrue);
  });

  test('a carried curve never flings the panes past their target', () {
    final carried = glideCurveFrom(const Cubic(0.2, 0, 0, 1), 100);
    for (var step = 0; step <= 100; step++) {
      expect(carried.transform(step / 100), lessThanOrEqualTo(1 + 1e-9));
    }
  });

  test('a curve slope reads how fast the curve climbs', () {
    expect(curveSlope(Curves.linear, 0.5), closeTo(1, 1e-9));
    expect(curveSlope(const Cubic(0.2, 0, 0, 1), 0), closeTo(0, 0.3));
  });

  test('a size change mid-glide or under Reduce Motion lands at once', () {
    const expand = Duration(milliseconds: 300);
    expect(glideSizeDuration(reduce: false, moving: false, duration: expand), expand);
    expect(glideSizeDuration(reduce: false, moving: true, duration: expand), AppMotion.instant);
    expect(glideSizeDuration(reduce: true, moving: false, duration: expand), AppMotion.instant);
  });

  test(
    'a gliding pane never paints its content under the side column, in any pose or direction',
    () {
      final poses = [
        (layout(DisplayWire.bookWide), layout(DisplayWire.flatWide), widePadding),
        (layout(mirroredWide(folded: true)), layout(mirroredWide(folded: false)), mirroredPadding),
      ];
      for (final (book, open, padding) in poses) {
        final column = open.sideColumn!.rect;
        for (final (from, to) in [(book, open), (open, book)]) {
          for (final pane in [(PaneLayout l) => l.leading, (PaneLayout l) => l.detail]) {
            for (final alignment in [Alignment.topLeft, Alignment.topRight]) {
              final frames = paneGlideFrames(
                from: from,
                to: to,
                pane: pane,
                alignment: alignment,
                padding: padding,
              );
              for (final (:frame, :content, :target, :clip) in frames) {
                final words = target.padding.deflateRect(content).intersect(clip.visible);
                expect(words.isEmpty || !words.deflate(1e-6).overlaps(column), isTrue);
                expect(frame.contains(clip.visible.topLeft), isTrue);
                expect(frame.contains(clip.visible.bottomRight - const Offset(1e-9, 1e-9)), isTrue);
              }
              expect(frames.last.clip.visible, frames.last.frame);
              expect(frames.last.clip.fade, EdgeInsets.zero);
              expect(frames.last.clip.ground, isEmpty);
            }
          }
        }
      }
    },
  );

  test('unfolding a journal wider than its frame ends it where the settled journal ends', () {
    final book = layout(DisplayWire.bookWide);
    final open = layout(DisplayWire.flatWide);
    final column = open.sideColumn!.rect;
    final frames = paneGlideFrames(
      from: book,
      to: open,
      pane: (l) => l.detail,
      alignment: Alignment.topLeft,
      padding: widePadding,
    );
    for (final (:frame, :content, target: _, :clip) in frames.sublist(1, 120)) {
      expect(content.right, greaterThan(column.left));
      expect(clip.visible, Rect.fromLTRB(frame.left, frame.top, column.left, frame.bottom));
      expect(clip.fade.right, greaterThan(0));
      expect(clip.fade.right, lessThanOrEqualTo(AppDuo.glideFade));
      expect(clip.fade.left, 0);
      expect(clip.ground, hasLength(1));
      expect(
        clip.ground.single,
        rectMoreOrLessEquals(
          Rect.fromLTRB(column.left, frame.top, frame.right, frame.bottom),
          epsilon: 1e-6,
        ),
      );
    }
  });

  test('in right to left the unfolding journal runs past the fold side, never the column', () {
    final frames = paneGlideFrames(
      from: layout(DisplayWire.bookWide),
      to: layout(DisplayWire.flatWide),
      pane: (l) => l.detail,
      alignment: Alignment.topRight,
      padding: widePadding,
    );
    for (final (:frame, :content, target: _, :clip) in frames.sublist(1, 120)) {
      expect(content.left, lessThan(frame.left));
      expect(clip.visible, frame);
      expect(clip.fade.left, greaterThan(0));
      expect(clip.fade.right, 0);
    }
  });

  test('a sidebar growing toward the fold is cut at its frame with a soft edge that fades out', () {
    final frames = paneGlideFrames(
      from: layout(DisplayWire.flatWide),
      to: layout(DisplayWire.bookWide),
      pane: (l) => l.leading,
      alignment: Alignment.topLeft,
      padding: widePadding,
    );
    final depths = [for (final glide in frames) glide.clip.fade.right];
    for (final (:frame, content: _, target: _, :clip) in frames.sublist(1, 120)) {
      expect(clip.visible, frame);
      expect(clip.fade.right, greaterThan(0));
      expect(clip.fade.right, lessThanOrEqualTo(AppDuo.glideFade));
    }
    expect(depths.first, AppDuo.glideFade);
    expect(depths.last, 0);
    expect(depths[119], lessThan(depths[60]));
  });

  test('a page left short of its frame by folding is grounded over the bare strip', () {
    final frames = paneGlideFrames(
      from: layout(DisplayWire.flatWide),
      to: layout(DisplayWire.bookWide),
      pane: (l) => l.detail,
      alignment: Alignment.topLeft,
      padding: widePadding,
    );
    for (final (:frame, :content, target: _, :clip) in frames.sublist(1, 120)) {
      expect(clip.visible, frame);
      expect(clip.fade, EdgeInsets.zero);
      expect(clip.ground, hasLength(1));
      expect(
        clip.ground.single,
        rectMoreOrLessEquals(
          Rect.fromLTRB(content.right, frame.top, frame.right, frame.bottom),
          epsilon: 1e-6,
        ),
      );
    }
  });

  test('a laptop pose sheet taller than its frame never rises past the status bar', () {
    final laptop = PaneReflow.fromLayout(
      layout(DisplayWire.laptop),
      window: tallSize,
      padding: tallPadding,
    );
    final open = PaneReflow.fromLayout(
      layout(DisplayWire.flatTall),
      window: tallSize,
      padding: tallPadding,
    );
    Rect sheetOf(PaneReflow reflow) {
      final sheet = reflow.sheetFor(null);
      return duoSheetFrame(region: sheet.region, padding: sheet.padding);
    }

    final target = sheetOf(open);
    for (var step = 1; step < 120; step++) {
      final frame = sheetOf(interpolateReflow(laptop, open, step / 120));
      final content = Alignment.bottomCenter.inscribe(target.size, frame);
      final clip = glideClip(
        frame: frame,
        content: content,
        safe: paneInsets(tallPadding, frame, tallSize),
      );
      expect(content.top, lessThan(frame.top));
      expect(clip.visible.top, greaterThanOrEqualTo(tallPadding.top));
      expect(clip.visible.bottom, frame.bottom);
      expect(clip.fade, EdgeInsets.zero);
    }
  });

  test('a surface at rest shows its whole frame with no soft edge and no ground', () {
    const frame = Rect.fromLTWH(0, 0, 402, 874);
    final clip = glideClip(frame: frame, content: frame, safe: iphonePadding, fade: 20);
    expect(clip.visible, frame);
    expect(clip.fade, EdgeInsets.zero);
    expect(clip.ground, isEmpty);
  });

  test('content glided wholly off its frame leaves the frame to its ground', () {
    const frame = Rect.fromLTWH(100, 0, 200, 400);
    final clip = glideClip(frame: frame, content: const Rect.fromLTWH(400, 0, 200, 400));
    expect(clip.ground, [frame]);
  });
}

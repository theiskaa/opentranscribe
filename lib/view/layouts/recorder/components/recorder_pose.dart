import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';
import 'package:opentranscribe/view/widgets/pane_glide.dart';
import 'package:opentranscribe/view/widgets/safe_sides.dart';
import 'package:opentranscribe/view/widgets/side_column.dart';

enum RecorderBlock { header, continuing, wave, words, notice, controls, language }

Pane recorderPermissionPane(PaneLayout layout) =>
    layout.recorder.arrangement == RecorderArrangement.column && layout.fold == null
    ? layout.leading
    : Pane(rect: centeredRecorderRegion(layout), padding: EdgeInsets.zero);

/// The phone recorder's blocks: the header across the window, the instrument
/// and the words down the safe column. Every other arrangement is
/// [recorderCentered].
Map<RecorderBlock, Rect> recorderBlockRects(
  PaneLayout layout, {
  required Map<RecorderBlock, double> heights,
  required double barHeight,
  required TextDirection direction,
  Size languageSize = Size.zero,
}) {
  final recorder = layout.recorder;
  final safe = recorder.first.expandToInclude(recorder.second ?? recorder.first);
  final window = layout.leading.rect.expandToInclude(layout.detail.rect);
  double height(RecorderBlock block) => heights[block] ?? 0;
  const inset = AppRecorderLayout.columnInset;
  Rect block(RecorderBlock id, double top) =>
      Rect.fromLTWH(safe.left + inset, top, math.max(0, safe.width - inset * 2), height(id));

  final header = Rect.fromLTWH(window.left, window.top, window.width, height(RecorderBlock.header));
  final contentHeight =
      height(RecorderBlock.continuing) +
      height(RecorderBlock.wave) +
      AppSpacing.lg +
      height(RecorderBlock.words);
  final restingNoticeTop =
      safe.bottom - AppSpacing.xl - height(RecorderBlock.controls) - height(RecorderBlock.notice);
  final notice = block(
    RecorderBlock.notice,
    math.max(restingNoticeTop, header.bottom + contentHeight),
  );
  final free = math.max(0, notice.top - header.bottom - contentHeight);
  final continuing = block(
    RecorderBlock.continuing,
    header.bottom +
        free *
            AppRecorderLayout.upperSpace /
            (AppRecorderLayout.upperSpace + AppRecorderLayout.lowerSpace),
  );
  final wave = block(RecorderBlock.wave, continuing.bottom);
  return {
    RecorderBlock.header: header,
    RecorderBlock.continuing: continuing,
    RecorderBlock.wave: wave,
    RecorderBlock.words: block(RecorderBlock.words, wave.bottom + AppSpacing.lg),
    RecorderBlock.notice: notice,
    RecorderBlock.controls: block(RecorderBlock.controls, notice.bottom),
    RecorderBlock.language: recorderLanguageRect(
      layout,
      size: languageSize,
      barHeight: barHeight,
      direction: direction,
    ),
  };
}

/// The language control's seat: atop the side column when the recorder
/// arranges its blocks across the display, else at the trailing end of the
/// recorder's bar.
Rect recorderLanguageRect(
  PaneLayout layout, {
  required Size size,
  required double barHeight,
  required TextDirection direction,
}) {
  final side = layout.sideColumn;
  if (side != null && layout.recorder.arrangement != RecorderArrangement.column) {
    final seat = columnControlSlots(side.upperSlot, [size], occlusions: side.occlusions);
    if (seat.isNotEmpty) return seat.single;
  }
  final first = layout.recorder.first;
  return Rect.fromLTWH(
    direction == TextDirection.ltr
        ? first.right - AppSpacing.md - size.width
        : first.left + AppSpacing.md,
    first.top + (barHeight - size.height) / 2,
    size.width,
    size.height,
  );
}

/// Whether the recorder lays out as one centred stack: on the Duo's inner
/// display at regular width, and wherever the layout arranges its blocks
/// across the display, which only the centred stack draws.
bool recorderCentered({
  required bool innerDisplay,
  required bool regular,
  required RecorderArrangement arrangement,
}) => (innerDisplay && regular) || arrangement != RecorderArrangement.column;

/// [recorderCentered] for the window [context] lays out in.
bool recorderCenteredOf(BuildContext context) {
  final panes = PaneLayoutScope.maybeTrackerOf(context, PaneAspect.layout);
  return panes != null &&
      recorderCentered(
        innerDisplay: panes.innerDisplay,
        regular: panes.regular,
        arrangement: panes.layout.recorder.arrangement,
      );
}

/// The blocks of the Duo recorder's one centered stack, top to bottom.
const centeredRecorderOrder = [
  RecorderBlock.header,
  RecorderBlock.continuing,
  RecorderBlock.wave,
  RecorderBlock.words,
  RecorderBlock.notice,
  RecorderBlock.controls,
];

/// The one column every block of the Duo recorder shares: the phone
/// recorder's inset, never wider than the widest phone's, centred in [region].
Rect centeredRecorderColumn(Rect region) {
  final width = math.min(
    AppRecorderLayout.contentWidth,
    math.max(0.0, region.width - AppRecorderLayout.columnInset * 2),
  );
  return Rect.fromLTWH(region.center.dx - width / 2, region.top, width, region.height);
}

/// The space above [block] in the centred stack.
double centeredRecorderGap(RecorderBlock block) => switch (block) {
  RecorderBlock.continuing || RecorderBlock.notice => AppSpacing.xxxl,
  RecorderBlock.words => AppSpacing.lg,
  _ => 0,
};

class RecorderPose extends StatefulWidget {
  const RecorderPose({
    required this.header,
    required this.continuing,
    required this.wave,
    required this.words,
    required this.notice,
    required this.controls,
    required this.language,
    this.centered = false,
    super.key,
  });

  final Widget header;
  final Widget continuing;
  final Widget wave;
  final Widget words;
  final Widget notice;
  final Widget controls;
  final Widget language;
  final bool centered;

  @override
  State<RecorderPose> createState() => _RecorderPoseState();
}

class _RecorderPoseState extends State<RecorderPose> {
  // Reparent the existing waveform and word window when the cover changes the layout.
  final _keys = {for (final block in RecorderBlock.values) block: GlobalKey()};

  @override
  Widget build(BuildContext context) {
    final tracker = PaneLayoutScope.trackerOf(context);
    final media = windowMediaOf(context, tracker);
    final blocks = {
      RecorderBlock.header: widget.header,
      RecorderBlock.continuing: widget.continuing,
      RecorderBlock.wave: widget.wave,
      RecorderBlock.words: widget.words,
      RecorderBlock.notice: widget.notice,
      RecorderBlock.controls: widget.controls,
      RecorderBlock.language: widget.language,
    };
    if (widget.centered) {
      // Laid out on the target region once; only its frame glides.
      final contentMedia = paneMediaData(
        media,
        Pane(rect: centeredRecorderRegion(tracker.layout), padding: EdgeInsets.zero),
      );
      final barHeight = context.theme.topBar.height;
      final direction = Directionality.of(context);
      return Stack(
        children: [
          const SideColumnGround(window: true),
          PaneGlidePositioned(
            rectOf: (reflow) => reflow.recorderRegion,
            // Centered content keeps its center while the region grows or
            // shrinks, where a leading edge would jump it at the glide's start.
            alignment: Alignment.center,
            ground: context.theme.screens.recorder,
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppRecorderLayout.verticalInset,
                      ),
                      child: SizedBox(
                        width: centeredRecorderColumn(Offset.zero & constraints.biggest).width,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final block in centeredRecorderOrder) ...[
                              if (centeredRecorderGap(block) > 0)
                                SizedBox(height: centeredRecorderGap(block)),
                              _PoseBlock(
                                key: _keys[block],
                                media: contentMedia,
                                child: blocks[block]!,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          PaneGlidePositioned(
            rectOf: (reflow) => recorderLanguageRect(
              reflow.layout,
              size: const Size.square(AppSizes.barControl),
              barHeight: barHeight,
              direction: direction,
            ),
            child: _PoseBlock(
              key: _keys[RecorderBlock.language],
              media: media,
              child: widget.language,
            ),
          ),
        ],
      );
    }
    final layout = PaneGlide.of(context).shown.layout;
    final body = safeSidesData(media);
    return Stack(
      children: [
        const SideColumnGround(window: true),
        CustomMultiChildLayout(
          delegate: _RecorderPoseLayout(
            layout: layout,
            barHeight: context.theme.topBar.height,
            direction: Directionality.of(context),
          ),
          children: [
            for (final block in RecorderBlock.values)
              LayoutId(
                id: block,
                child: _PoseBlock(
                  key: _keys[block],
                  media: block == RecorderBlock.header || block == RecorderBlock.language
                      ? media
                      : body,
                  child: blocks[block]!,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// One recorder block under the media it lays out with, keyed so it keeps its
/// state when the pose moves it.
class _PoseBlock extends StatelessWidget {
  const _PoseBlock({required this.media, required this.child, super.key});

  final MediaQueryData media;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(data: media, child: child);
}

class _RecorderPoseLayout extends MultiChildLayoutDelegate {
  _RecorderPoseLayout({required this.layout, required this.barHeight, required this.direction});

  final PaneLayout layout;
  final double barHeight;
  final TextDirection direction;

  @override
  void performLayout(Size size) {
    final widths = recorderBlockRects(
      layout,
      heights: const {},
      barHeight: barHeight,
      direction: direction,
    );
    final heights = <RecorderBlock, double>{};
    for (final block in RecorderBlock.values) {
      if (block == RecorderBlock.language) continue;
      heights[block] = layoutChild(
        block,
        BoxConstraints.tightFor(width: widths[block]!.width),
      ).height;
    }
    final language = layoutChild(
      RecorderBlock.language,
      const BoxConstraints(maxWidth: AppSizes.barControl, maxHeight: AppSizes.barControl),
    );
    final rects = recorderBlockRects(
      layout,
      heights: heights,
      barHeight: barHeight,
      direction: direction,
      languageSize: language,
    );
    for (final block in RecorderBlock.values) {
      positionChild(block, rects[block]!.topLeft);
    }
  }

  @override
  bool shouldRelayout(_RecorderPoseLayout oldDelegate) =>
      layout != oldDelegate.layout ||
      barHeight != oldDelegate.barHeight ||
      direction != oldDelegate.direction;
}

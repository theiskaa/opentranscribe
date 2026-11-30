import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/app_motion.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';

bool paneGlides({
  required PaneLayout previous,
  required PaneLayout next,
  required bool supported,
  required bool previouslySettled,
  required bool settled,
  required bool cover,
  required bool reduceMotion,
}) =>
    supported &&
    previouslySettled &&
    settled &&
    !cover &&
    !reduceMotion &&
    (next.mode == PaneMode.split ||
        next.recorder.arrangement != RecorderArrangement.column ||
        next.fold != null ||
        previous.fold != null) &&
    previous.mode == next.mode &&
    previous.recorder.arrangement == next.recorder.arrangement &&
    // A fold appearing glides too: the content already sits on it at the
    // first frame, so travelling off it beats a cut. Two different folds are
    // a rotation, which swaps.
    (previous.fold == next.fold || previous.fold == null || next.fold == null);

PaneLayout interpolatePanes(PaneLayout from, PaneLayout to, double t) {
  if (t == 0) return from;
  if (t == 1) return to;
  Pane pane(Pane a, Pane b) => Pane(
    rect: Rect.lerp(a.rect, b.rect, t)!,
    padding: EdgeInsets.lerp(a.padding, b.padding, t)!,
    barToSideColumn: b.barToSideColumn,
  );
  final leading = pane(from.leading, to.leading);
  return PaneLayout(
    mode: to.mode,
    leading: leading,
    detail: pane(from.detail, to.detail),
    recorder: RecorderLayout(
      arrangement: to.recorder.arrangement,
      first: Rect.lerp(from.recorder.first, to.recorder.first, t)!,
      second: Rect.lerp(from.recorder.second, to.recorder.second, t),
    ),
    modal: to.modal,
    divider: glideDivider(from: from.divider, to: to.divider, leading: leading.rect, t: t),
    fold: to.fold,
    sideColumn: to.sideColumn,
  );
}

/// The divider between gliding panes. One that only one end has rides the
/// leading pane's trailing edge rather than sweeping in from the window origin.
Rect? glideDivider({
  required Rect? from,
  required Rect? to,
  required Rect leading,
  required double t,
}) {
  if (from != null && to != null) return Rect.lerp(from, to, t);
  final line = from ?? to;
  return line == null ? null : Rect.fromLTWH(leading.right, line.top, line.width, line.height);
}

typedef SheetReflow = ({Rect region, EdgeInsets padding});

@immutable
class PaneReflow {
  const PaneReflow._({required this.layout, required this.recorderRegion, required this._sheets});

  factory PaneReflow.fromLayout(
    PaneLayout layout, {
    required Size window,
    required EdgeInsets padding,
  }) {
    SheetReflow sheet(PaneRole? source) {
      final region = modalRegions(layout: layout, source: source, window: window).sheet;
      return (region: region, padding: paneInsets(padding, region, window));
    }

    return PaneReflow._(
      layout: layout,
      recorderRegion: centeredRecorderRegion(layout),
      sheets: {
        for (final source in <PaneRole?>[null, ...PaneRole.values]) source: sheet(source),
      },
    );
  }

  final PaneLayout layout;
  final Rect recorderRegion;
  final Map<PaneRole?, SheetReflow> _sheets;

  SheetReflow sheetFor(PaneRole? source) => _sheets[source]!;

  @override
  bool operator ==(Object other) =>
      other is PaneReflow &&
      other.layout == layout &&
      other.recorderRegion == recorderRegion &&
      mapEquals(other._sheets, _sheets);

  @override
  int get hashCode => Object.hash(layout, recorderRegion, Object.hashAllUnordered(_sheets.values));
}

PaneReflow interpolateReflow(PaneReflow from, PaneReflow to, double t) => PaneReflow._(
  layout: interpolatePanes(from.layout, to.layout, t),
  recorderRegion: Rect.lerp(from.recorderRegion, to.recorderRegion, t)!,
  sheets: {
    for (final source in <PaneRole?>[null, ...PaneRole.values])
      source: (
        region: Rect.lerp(from.sheetFor(source).region, to.sheetFor(source).region, t)!,
        padding: EdgeInsets.lerp(from.sheetFor(source).padding, to.sheetFor(source).padding, t)!,
      ),
  },
);

/// What a gliding surface shows of its [content] inside its [frame]: the
/// content paints within [visible], softens over [fade] at each edge, and the
/// frame's ground covers [ground], the parts the content leaves bare.
typedef GlideClip = ({Rect visible, EdgeInsets fade, List<Rect> ground});

const double _glideSlack = 1e-6;

/// Where [content] may paint inside [frame], in one coordinate space. An edge
/// the content runs past stops where the settled layout would for this frame,
/// inside its [safe] insets (the side column, the home indicator), and fades
/// over up to [fade] pixels, never more than it runs past, so the soft edge
/// is gone by the landing. Every other edge keeps the frame's.
GlideClip glideClip({
  required Rect frame,
  required Rect content,
  EdgeInsets safe = EdgeInsets.zero,
  double fade = 0,
}) {
  final pastLeft = frame.left - content.left;
  final pastTop = frame.top - content.top;
  final pastRight = content.right - frame.right;
  final pastBottom = content.bottom - frame.bottom;
  final left = pastLeft > _glideSlack ? frame.left + safe.left : frame.left;
  final top = pastTop > _glideSlack ? frame.top + safe.top : frame.top;
  final right = math.max(left, pastRight > _glideSlack ? frame.right - safe.right : frame.right);
  final bottom = math.max(
    top,
    pastBottom > _glideSlack ? frame.bottom - safe.bottom : frame.bottom,
  );
  final visible = Rect.fromLTRB(left, top, right, bottom);
  double depth(double past, double extent) =>
      past > _glideSlack ? math.min(math.min(fade, past), extent / 2) : 0;
  final shown = visible.intersect(content);
  return (
    visible: visible,
    fade: EdgeInsets.fromLTRB(
      depth(pastLeft, visible.width),
      depth(pastTop, visible.height),
      depth(pastRight, visible.width),
      depth(pastBottom, visible.height),
    ),
    ground: shown.width <= 0 || shown.height <= 0
        ? [frame]
        : [
            if (shown.top - frame.top > _glideSlack)
              Rect.fromLTRB(frame.left, frame.top, frame.right, shown.top),
            if (frame.bottom - shown.bottom > _glideSlack)
              Rect.fromLTRB(frame.left, shown.bottom, frame.right, frame.bottom),
            if (shown.left - frame.left > _glideSlack)
              Rect.fromLTRB(frame.left, shown.top, shown.left, shown.bottom),
            if (frame.right - shown.right > _glideSlack)
              Rect.fromLTRB(shown.right, shown.top, frame.right, shown.bottom),
          ],
  );
}

/// How fast [curve] climbs at [progress], in curve units per unit of progress.
/// Read across a few hundredths: a [Cubic] solves to a thousandth only.
double curveSlope(Curve curve, double progress) {
  const step = 0.02;
  final a = math.max(0.0, progress - step);
  final b = math.min(1.0, progress + step);
  return b > a ? (curve.transform(b) - curve.transform(a)) / (b - a) : 0;
}

List<double> _travel(PaneReflow from, PaneReflow to) => [
  for (final (a, b) in [
    (from.layout.leading.rect, to.layout.leading.rect),
    (from.layout.detail.rect, to.layout.detail.rect),
    (from.recorderRegion, to.recorderRegion),
  ]) ...[b.left - a.left, b.top - a.top, b.right - a.right, b.bottom - a.bottom],
];

/// The progress speed a retargeted glide leaves at, so the panes keep their
/// motion: [speed] along the travel from [previousFrom] to [previousTo],
/// projected onto the new travel from [shown] to [next]. Negative when the new
/// travel turns back; zero when it goes nowhere.
double glideRetargetSpeed({
  required PaneReflow previousFrom,
  required PaneReflow previousTo,
  required PaneReflow shown,
  required PaneReflow next,
  required double speed,
}) {
  if (speed == 0) return 0;
  final previous = _travel(previousFrom, previousTo);
  final upcoming = _travel(shown, next);
  var along = 0.0;
  var length = 0.0;
  for (var i = 0; i < upcoming.length; i++) {
    along += previous[i] * upcoming[i];
    length += upcoming[i] * upcoming[i];
  }
  return length < 1e-6 ? 0 : speed * along / length;
}

/// [base] leaving at [slope] (curve units per unit of progress) instead of
/// from rest, its landing untouched, so a retarget carries the panes' speed.
/// A slope that would fling past the target is held back.
Curve glideCurveFrom(Curve base, double slope) {
  if (base is! Cubic || slope == 0) return base;
  return Cubic(base.a, (base.a * slope).clamp(-0.5, 1.0), base.c, base.d);
}

/// A surface's [shown] geometry, which its frame travels on, and its
/// [target], which its content lays out on.
typedef PaneGlideFrames = ({PaneReflow shown, PaneReflow target});

enum _GlideAspect { frame, moving }

class PaneGlide extends StatefulWidget {
  const PaneGlide({required this.child, super.key});

  final Widget child;

  /// The displayed and the target geometry. A dependent rebuilds every frame of
  /// a glide, so only frames read it; content reads the target from the scope.
  static PaneGlideFrames of(BuildContext context) {
    final glide = InheritedModel.inheritFrom<_PanePresentation>(
      context,
      aspect: _GlideAspect.frame,
    );
    if (glide != null) return (shown: glide.shown, target: glide.target);
    final panes = PaneLayoutScope.trackerOf(context);
    final reflow = PaneReflow.fromLayout(
      panes.layout,
      window: panes.media.size,
      padding: panes.media.padding,
    );
    return (shown: reflow, target: reflow);
  }

  /// Whether the pane geometry is travelling. Changes only as a glide starts
  /// and lands.
  static bool movingOf(BuildContext context) =>
      InheritedModel.inheritFrom<_PanePresentation>(context, aspect: _GlideAspect.moving)?.moving ??
      false;

  @override
  State<PaneGlide> createState() => _PaneGlideState();
}

/// What an [AnimatedSize] runs for while pane geometry may move: instant
/// under Reduce Motion or mid-glide, so a rewrap at the glide's target never
/// animates on top of the glide.
Duration glideSizeDuration({
  required bool reduce,
  required bool moving,
  required Duration duration,
}) => reduce || moving ? AppMotion.instant : duration;

class _PaneGlideState extends State<PaneGlide> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, value: 1);
  PaneReflow? _from;
  PaneReflow? _target;
  bool _settled = false;
  bool _refolding = false;
  Curve _curve = Curves.linear;

  PaneReflow get _shown => interpolateReflow(_from!, _target!, _curve.transform(_clock.value));

  double _seconds(Duration? duration) =>
      (duration ?? Duration.zero).inMicroseconds / Duration.microsecondsPerSecond;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final panes = PaneLayoutScope.trackerOf(context);
    final next = panes.layout;
    final previous = _target?.layout;
    final glide =
        previous != null &&
        paneGlides(
          previous: previous,
          next: next,
          supported: panes.supported,
          previouslySettled: _settled,
          settled: panes.settled,
          cover: panes.cover,
          reduceMotion: panes.media.disableAnimations,
        );
    _settled = panes.settled;
    if (previous == next && glide) return;
    final target = PaneReflow.fromLayout(
      next,
      window: panes.media.size,
      padding: panes.media.padding,
    );
    if (!glide) {
      _from = target;
      _target = target;
      _clock.value = 1;
      return;
    }
    final motion = context.motionNow;
    final moving = _clock.isAnimating;
    // A follow-up mid-glide keeps the family it is in: switching curves there
    // reads as a hitch.
    final refolding = moving ? _refolding : (previous.fold == null) != (next.fold == null);
    final duration = refolding ? motion.duoReflow : motion.indicator;
    final base = refolding ? motion.duoReflowCurve : motion.indicatorCurve;
    final shown = _shown;
    final speed = moving
        ? glideRetargetSpeed(
            previousFrom: _from!,
            previousTo: _target!,
            shown: shown,
            next: target,
            speed: curveSlope(_curve, _clock.value) / math.max(1e-6, _seconds(_clock.duration)),
          )
        : 0.0;
    _curve = glideCurveFrom(base, speed * _seconds(duration));
    _refolding = refolding;
    _from = shown;
    _target = target;
    _clock.duration = duration;
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _clock,
    child: widget.child,
    builder: (context, child) => _PanePresentation(
      shown: _shown,
      target: _target!,
      moving: _clock.isAnimating,
      child: child!,
    ),
  );
}

class _PanePresentation extends InheritedModel<_GlideAspect> {
  const _PanePresentation({
    required this.shown,
    required this.target,
    required this.moving,
    required super.child,
  });

  final PaneReflow shown;
  final PaneReflow target;
  final bool moving;

  bool _frameChanged(_PanePresentation oldWidget) =>
      shown != oldWidget.shown || target != oldWidget.target;

  @override
  bool updateShouldNotify(_PanePresentation oldWidget) =>
      _frameChanged(oldWidget) || moving != oldWidget.moving;

  @override
  bool updateShouldNotifyDependent(_PanePresentation oldWidget, Set<_GlideAspect> dependencies) =>
      dependencies.any(
        (aspect) => switch (aspect) {
          _GlideAspect.frame => _frameChanged(oldWidget),
          _GlideAspect.moving => moving != oldWidget.moving,
        },
      );
}

/// Positions [child] on one surface of the pane glide, read by [rectOf]: its
/// frame travels on the displayed geometry while [child] lays out once at
/// the target's size, held by [alignment] and clipped to the frame.
class PaneGlidePositioned extends StatelessWidget {
  const PaneGlidePositioned({
    required this.rectOf,
    required this.child,
    this.alignment = AlignmentDirectional.topStart,
    this.ground,
    super.key,
  });

  final Rect Function(PaneReflow reflow) rectOf;
  final AlignmentGeometry alignment;

  /// What lies behind [child] ([GlideBox.ground]).
  final Color? ground;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glide = PaneGlide.of(context);
    final media = PaneLayoutScope.trackerOf(context).media;
    final frame = rectOf(glide.shown);
    final target = rectOf(glide.target);
    return Positioned.fromRect(
      rect: frame,
      child: GlideBox(
        size: target.size,
        alignment: alignment,
        clipBehavior: frame.size == target.size ? Clip.none : Clip.hardEdge,
        safe: paneInsets(media.padding, frame, media.size),
        ground: ground,
        child: child,
      ),
    );
  }
}

/// Lays [child] out at [size] whatever its own box measures, held inside it
/// by [alignment] and clipped by [clipBehavior] to what [glideClip] shows:
/// the box can travel and resize every frame without its content laying out
/// again.
class GlideBox extends SingleChildRenderObjectWidget {
  const GlideBox({
    required this.size,
    required super.child,
    this.alignment = AlignmentDirectional.topStart,
    this.clipBehavior = Clip.none,
    this.safe = EdgeInsets.zero,
    this.ground,
    super.key,
  });

  final Size size;
  final AlignmentGeometry alignment;
  final Clip clipBehavior;

  /// The box's own safe insets, which content running past an edge stays out of.
  final EdgeInsets safe;

  /// The color behind [child]: it fills what the content leaves bare and the
  /// clipped edges fade into it. Null leaves both bare and the cut hard.
  final Color? ground;

  @override
  RenderGlideBox createRenderObject(BuildContext context) => RenderGlideBox(
    content: size,
    alignment: alignment.resolve(Directionality.maybeOf(context)),
    clipBehavior: clipBehavior,
    safe: safe,
    ground: ground,
  );

  @override
  void updateRenderObject(BuildContext context, RenderGlideBox renderObject) {
    renderObject
      ..content = size
      ..alignment = alignment.resolve(Directionality.maybeOf(context))
      ..clipBehavior = clipBehavior
      ..safe = safe
      ..ground = ground;
  }
}

class RenderGlideBox extends RenderShiftedBox {
  RenderGlideBox({
    required this._content,
    required this._alignment,
    required this._clipBehavior,
    this._safe = EdgeInsets.zero,
    this._ground,
  }) : super(null);

  Size _content;
  set content(Size value) {
    if (_content == value) return;
    _content = value;
    markNeedsLayout();
  }

  Alignment _alignment;
  set alignment(Alignment value) {
    if (_alignment == value) return;
    _alignment = value;
    markNeedsLayout();
  }

  Clip _clipBehavior;
  set clipBehavior(Clip value) {
    if (_clipBehavior == value) return;
    _clipBehavior = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  EdgeInsets _safe;
  set safe(EdgeInsets value) {
    if (_safe == value) return;
    _safe = value;
    markNeedsPaint();
  }

  Color? _ground;
  set ground(Color? value) {
    if (_ground == value) return;
    _ground = value;
    markNeedsPaint();
  }

  final LayerHandle<ClipRectLayer> _clip = LayerHandle<ClipRectLayer>();

  GlideClip get _shows {
    final child = this.child;
    final frame = Offset.zero & size;
    return glideClip(
      frame: frame,
      content: child == null ? frame : (child.parentData! as BoxParentData).offset & child.size,
      safe: _safe,
      fade: _ground == null ? 0 : AppDuo.glideFade,
    );
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) => constraints.constrain(_content);

  @override
  void performLayout() {
    size = constraints.constrain(_content);
    final child = this.child;
    if (child == null) return;
    child.layout(BoxConstraints.tight(_content));
    // Only the frame moves and clips: the content keeps its target size.
    (child.parentData! as BoxParentData).offset = _alignment
        .inscribe(_content, Offset.zero & size)
        .topLeft;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_clipBehavior == Clip.none) {
      _clip.layer = null;
      super.paint(context, offset);
      return;
    }
    final shows = _shows;
    final ground = _ground;
    if (ground != null) {
      final paint = Paint()..color = ground;
      for (final rect in shows.ground) {
        context.canvas.drawRect(rect.shift(offset), paint);
      }
    }
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      shows.visible,
      super.paint,
      clipBehavior: _clipBehavior,
      oldLayer: _clip.layer,
    );
    if (ground != null && shows.fade != EdgeInsets.zero) {
      _paintFade(context.canvas, shows.visible.shift(offset), shows.fade, ground);
    }
  }

  static void _paintFade(Canvas canvas, Rect visible, EdgeInsets fade, Color ground) {
    final clear = ground.withValues(alpha: 0);
    void edge(Rect rect, Offset from, Offset to) {
      if (rect.isEmpty) return;
      canvas.drawRect(rect, Paint()..shader = ui.Gradient.linear(from, to, [clear, ground]));
    }

    final Rect(:left, :top, :right, :bottom) = visible;
    edge(
      Rect.fromLTRB(left, top, left + fade.left, bottom),
      Offset(left + fade.left, top),
      Offset(left, top),
    );
    edge(
      Rect.fromLTRB(right - fade.right, top, right, bottom),
      Offset(right - fade.right, top),
      Offset(right, top),
    );
    edge(
      Rect.fromLTRB(left, top, right, top + fade.top),
      Offset(left, top + fade.top),
      Offset(left, top),
    );
    edge(
      Rect.fromLTRB(left, bottom - fade.bottom, right, bottom),
      Offset(left, bottom - fade.bottom),
      Offset(left, bottom),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_clipBehavior != Clip.none && !_shows.visible.contains(position)) return false;
    return super.hitTestChildren(result, position: position);
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _clipBehavior == Clip.none ? null : _shows.visible;

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

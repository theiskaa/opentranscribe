import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/view/widgets/app_top_bar.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';

typedef ReadingAnchor = ({int character, double fraction});

/// A line of laid-out text, in the text's own coordinates.
typedef ReflowLine = ({double top, double height});

/// What the anchor reads of laid-out text.
abstract interface class ReflowText {
  /// The laid-out height.
  double get height;

  /// The first character of the line at [top].
  int lineStartAt(double top);

  /// The line holding [character]; past the end, the last line.
  ReflowLine lineOf(int character);
}

({ReadingAnchor? pending, ReadingAnchor? restore}) reflowAnchorFor({
  required bool supported,
  required bool settled,
  required ReadingAnchor? pending,
}) {
  if (!supported) return (pending: null, restore: null);
  if (!settled) return (pending: pending, restore: null);
  return (pending: null, restore: pending);
}

/// What a layout at [width] keeps: the width it records, which is always the
/// new one, and the anchor waiting for its restore. A width change adopts
/// [captured], read off the layout on screen before this one began, unless an
/// earlier change is still waiting; the first reading wins.
({double width, ReadingAnchor? pending}) reflowLayoutFor({
  required bool enabled,
  required double? laidOutWidth,
  required double width,
  required ReadingAnchor? captured,
  required ReadingAnchor? pending,
}) {
  final changed = laidOutWidth != null && laidOutWidth != width;
  return (width: width, pending: !enabled ? null : pending ?? (changed ? captured : null));
}

/// The scroll offset that puts [offset], a point [paragraphTop] down the
/// scroll content, back on the reading line [readingInset] below the top.
double reflowScrollOffset({
  required double paragraphTop,
  required double offset,
  required double readingInset,
  required double minScrollExtent,
  required double maxScrollExtent,
}) => (paragraphTop + offset - readingInset).clamp(
  minScrollExtent,
  math.max(minScrollExtent, maxScrollExtent),
);

ReadingAnchor? anchorAt(ReflowText text, double top) {
  if (top < 0 || top >= text.height) return null;
  final character = text.lineStartAt(top);
  final line = text.lineOf(character);
  return (
    character: character,
    fraction: line.height > 0 ? ((top - line.top) / line.height).clamp(0.0, 1.0) : 0.0,
  );
}

double offsetFor(ReflowText text, ReadingAnchor anchor) {
  final line = text.lineOf(anchor.character);
  return line.top + line.height * anchor.fraction.clamp(0.0, 1.0);
}

/// A paragraph's own layout as [ReflowText]: no second layout of the text.
class _ParagraphText implements ReflowText {
  const _ParagraphText(this.paragraph);

  final RenderParagraph paragraph;

  @override
  double get height => paragraph.size.height;

  @override
  int lineStartAt(double top) => paragraph
      .getPositionForOffset(
        Offset(paragraph.textDirection == TextDirection.rtl ? paragraph.size.width : 0, top),
      )
      .offset;

  @override
  ReflowLine lineOf(int character) {
    final length = paragraph.text.toPlainText(includeSemanticsLabels: false).length;
    if (length == 0) return (top: 0, height: paragraph.size.height);
    final at = character.clamp(0, length - 1);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: at, extentOffset: at + 1),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    if (boxes.isNotEmpty) {
      return (top: boxes.first.top, height: boxes.first.bottom - boxes.first.top);
    }
    final position = TextPosition(offset: at);
    return (
      top: paragraph.getOffsetForCaret(position, Rect.zero).dy,
      height: paragraph.getFullHeightForCaret(position),
    );
  }
}

/// What a paragraph's last layout depends on: while these still match, that
/// layout is the one on screen and can be read before the next one replaces it.
Object _layoutInputs(RenderParagraph paragraph) => (
  paragraph.text,
  paragraph.textScaler,
  paragraph.textDirection,
  paragraph.textAlign,
  paragraph.locale,
  paragraph.strutStyle,
  paragraph.maxLines,
  paragraph.textWidthBasis,
);

class ReflowAnchor extends StatelessWidget {
  const ReflowAnchor({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final panes = PaneLayoutScope.maybeTrackerOf(context, PaneAspect.layout);
    return _AnchorRenderWidget(
      position: Scrollable.maybeOf(context)?.position,
      enabled: panes?.supported == true,
      settled: panes?.settled == true,
      readingInset: AppTopBar.heightOf(context) + context.theme.topBar.fadeTail,
      child: child,
    );
  }
}

class _AnchorRenderWidget extends SingleChildRenderObjectWidget {
  const _AnchorRenderWidget({
    required this.position,
    required this.enabled,
    required this.settled,
    required this.readingInset,
    required super.child,
  });

  final ScrollPosition? position;
  final bool enabled;
  final bool settled;
  final double readingInset;

  @override
  _RenderAnchor createRenderObject(BuildContext context) => _RenderAnchor()
    ..position = position
    ..enabled = enabled
    ..settled = settled
    ..readingInset = readingInset;

  @override
  void updateRenderObject(BuildContext context, _RenderAnchor renderObject) {
    // The panes rebuild this before they lay out anew, so the layout on
    // screen is still there to read.
    renderObject.capture();
    renderObject
      ..position = position
      ..enabled = enabled
      ..settled = settled
      ..readingInset = readingInset;
  }
}

class _RenderAnchor extends RenderProxyBox {
  ScrollPosition? position;
  bool enabled = false;
  bool _settled = false;

  set settled(bool value) {
    if (_settled == value) return;
    _settled = value;
    markNeedsLayout();
  }

  double readingInset = 0;
  double? _width;
  Object? _laidOut;
  ReadingAnchor? _captured;
  ReadingAnchor? _pending;
  bool _scheduled = false;
  bool _clearing = false;

  RenderParagraph? _paragraph(RenderObject root) {
    if (root is RenderParagraph) return root;
    RenderParagraph? found;
    root.visitChildren((child) => found ??= _paragraph(child));
    return found;
  }

  double _paragraphTop(RenderParagraph paragraph) =>
      RenderAbstractViewport.of(paragraph).getOffsetToReveal(paragraph, 0).offset;

  /// Reads the reading place off the last layout, outside any layout: in one,
  /// only a parent may read its child's size, and a throw there would leave
  /// the transcript never laid out again.
  void capture() {
    final scroll = position;
    final paragraph = child == null ? null : _paragraph(child!);
    if (!enabled ||
        !attached ||
        scroll == null ||
        !scroll.hasPixels ||
        paragraph == null ||
        !paragraph.attached ||
        !paragraph.hasSize ||
        _laidOut != _layoutInputs(paragraph)) {
      return;
    }
    _captured = anchorAt(
      _ParagraphText(paragraph),
      scroll.pixels + readingInset - _paragraphTop(paragraph),
    );
    if (_clearing) return;
    _clearing = true;
    // Only the frame it was read for may use it.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _clearing = false;
      _captured = null;
    });
  }

  @override
  void performLayout() {
    super.performLayout();
    final kept = reflowLayoutFor(
      enabled: enabled,
      laidOutWidth: _width,
      width: constraints.maxWidth,
      captured: _captured,
      pending: _pending,
    );
    _captured = null;
    _width = kept.width;
    _pending = kept.pending;
    final paragraph = child == null ? null : _paragraph(child!);
    _laidOut = paragraph == null ? null : _layoutInputs(paragraph);
    final scroll = position;
    if (_pending == null || _scheduled) return;
    _scheduled = true;
    // The paragraph's new position is final only once its ancestors finish layout.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!attached || scroll == null || position != scroll) {
        _pending = null;
        return;
      }
      final decision = reflowAnchorFor(supported: enabled, settled: _settled, pending: _pending);
      _pending = decision.pending;
      final anchor = decision.restore;
      if (anchor == null) return;
      final paragraph = child == null ? null : _paragraph(child!);
      if (paragraph == null ||
          !paragraph.attached ||
          !paragraph.hasSize ||
          !scroll.hasContentDimensions) {
        return;
      }
      scroll.jumpTo(
        reflowScrollOffset(
          paragraphTop: _paragraphTop(paragraph),
          offset: offsetFor(_ParagraphText(paragraph), anchor),
          readingInset: readingInset,
          minScrollExtent: scroll.minScrollExtent,
          maxScrollExtent: scroll.maxScrollExtent,
        ),
      );
    });
  }
}

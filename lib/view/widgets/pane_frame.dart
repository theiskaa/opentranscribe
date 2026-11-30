import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/routes/routes.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/view/widgets/pane_glide.dart';

class PaneTracker extends ChangeNotifier {
  late PaneLayout layout;
  late MediaQueryData media;
  List<LocalKey> detailKeys = const [];
  Uri? selection;
  final readingSelection = ValueNotifier<PaneSelection?>(null);
  bool covered = false;
  bool supported = false;
  bool settled = false;
  bool cover = false;
  bool reduceTransparency = false;
  bool regular = false;
  bool innerDisplay = false;

  /// Whether the Duo's own styling applies ([duoPolishEnabled]). Not
  /// [innerDisplay]: the inner display held upright keeps the phone look.
  bool get duoPolish => duoPolishEnabled(
    layout: layout,
    innerDisplay: innerDisplay,
    regular: regular,
    window: media.size,
  );

  PaneStack _stack = const PaneStack();
  bool _initialized = false;

  bool update({
    required PaneLayout layout,
    required MediaQueryData media,
    required bool settled,
    required bool supported,
    required bool cover,
    required RouteMatchList matches,
    required bool selectionOnTop,
    bool reduceTransparency = false,
    bool regular = false,
    bool innerDisplay = false,
  }) {
    final oldLayout = supported == this.supported && cover == this.cover && _initialized
        ? this.layout
        : null;
    final oldMedia = _initialized ? this.media : media;
    final oldKeys = detailKeys;
    final oldSelection = selection;
    final oldCovered = covered;
    final oldSettled = this.settled;
    final oldTransparency = this.reduceTransparency;
    final oldRegular = this.regular;
    final oldInnerDisplay = this.innerDisplay;
    final details = matches.matches.where(
      (match) =>
          match.route is GoRoute && Routes.detailNames.contains((match.route as GoRoute).name),
    );
    detailKeys = details.map((match) => match.pageKey).toList();
    final root = details.firstOrNull;
    selection = root == null
        ? null
        : root is ImperativeRouteMatch
        ? root.matches.uri
        : matches.uri;
    if (oldSelection != selection) readingSelection.value = null;
    covered = matches.matches.any(
      (match) =>
          match.route is GoRoute &&
          {Routes.recordName, Routes.onboardingName}.contains((match.route as GoRoute).name),
    );
    _stack = _stack.select(root == null ? null : (root.pageKey, selection.toString()));
    final result = _stack.layout(
      mode: layout.mode,
      settled: settled,
      detailDepth: detailKeys.length,
      covered: covered,
      selectionOnTop: selectionOnTop,
    );
    _stack = result.stack;
    this.supported = supported;
    this.settled = settled;
    this.cover = cover;
    this.reduceTransparency = reduceTransparency;
    this.regular = regular;
    this.innerDisplay = innerDisplay;
    this.layout = layout;
    this.media = media;
    _initialized = true;
    if (oldLayout != layout ||
        !samePaneMedia(oldMedia, media) ||
        !listEquals(oldKeys, detailKeys) ||
        oldSelection != selection ||
        oldCovered != covered ||
        oldSettled != settled ||
        oldTransparency != reduceTransparency ||
        oldRegular != regular ||
        oldInnerDisplay != innerDisplay) {
      notifyListeners();
    }
    return result.popSelection;
  }

  void consumeCollapse() => _stack = _stack.consumeCollapse();

  void touch(PaneRole pane) => _stack = _stack.touch(pane);

  @override
  void dispose() {
    readingSelection.dispose();
    super.dispose();
  }
}

/// A keyboard inset alone never changes the pane media: a frame reads it live
/// from its ambient MediaQuery instead, so the scope stays quiet while it moves.
bool samePaneMedia(MediaQueryData a, MediaQueryData b) =>
    a.copyWith(viewInsets: EdgeInsets.zero) == b.copyWith(viewInsets: EdgeInsets.zero);

/// The window's media with the live keyboard inset, for a [context] under the
/// window's own MediaQuery.
MediaQueryData windowMediaOf(BuildContext context, PaneTracker tracker) =>
    tracker.media.copyWith(viewInsets: MediaQuery.viewInsetsOf(context));

/// What a [PaneLayoutScope] dependent rebuilds for. [media] also covers
/// [layout], and [mode] and [duoPolish] are the narrow questions most widgets ask.
enum PaneAspect { mode, duoPolish, layout, media }

class PaneLayoutScope extends InheritedModel<PaneAspect> {
  PaneLayoutScope({required this.tracker, required super.child, super.key})
    : layout = tracker.layout,
      media = tracker.media,
      supported = tracker.supported,
      settled = tracker.settled,
      cover = tracker.cover,
      reduceTransparency = tracker.reduceTransparency,
      regular = tracker.regular,
      innerDisplay = tracker.innerDisplay,
      covered = tracker.covered,
      detailKeys = List.unmodifiable(tracker.detailKeys),
      duoPolish = tracker.duoPolish;

  final PaneTracker tracker;
  final PaneLayout layout;
  final MediaQueryData media;
  final bool supported;
  final bool settled;
  final bool cover;
  final bool reduceTransparency;
  final bool regular;

  /// Settled on the Duo's inner display ([duoInnerDisplay]).
  final bool innerDisplay;
  final bool covered;
  final List<LocalKey> detailKeys;
  final bool duoPolish;

  /// The tracker, rebuilding [context] only when [aspect] changes.
  static PaneTracker trackerOf(BuildContext context, [PaneAspect aspect = PaneAspect.media]) =>
      maybeTrackerOf(context, aspect)!;

  static PaneTracker? maybeTrackerOf(
    BuildContext context, [
    PaneAspect aspect = PaneAspect.media,
  ]) => InheritedModel.inheritFrom<PaneLayoutScope>(context, aspect: aspect)?.tracker;

  /// The tracker without a dependency, for a reader that listens to it directly
  /// or only needs it once.
  static PaneTracker? peekTracker(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PaneLayoutScope>()?.tracker;

  bool _layoutChanged(PaneLayoutScope oldWidget) =>
      layout != oldWidget.layout ||
      supported != oldWidget.supported ||
      settled != oldWidget.settled ||
      cover != oldWidget.cover ||
      reduceTransparency != oldWidget.reduceTransparency ||
      regular != oldWidget.regular ||
      innerDisplay != oldWidget.innerDisplay ||
      covered != oldWidget.covered ||
      !listEquals(detailKeys, oldWidget.detailKeys);

  @override
  bool updateShouldNotify(PaneLayoutScope oldWidget) =>
      _layoutChanged(oldWidget) || !samePaneMedia(media, oldWidget.media);

  @override
  bool updateShouldNotifyDependent(PaneLayoutScope oldWidget, Set<PaneAspect> dependencies) =>
      dependencies.any(
        (aspect) => switch (aspect) {
          PaneAspect.mode => layout.mode != oldWidget.layout.mode,
          PaneAspect.duoPolish => duoPolish != oldWidget.duoPolish,
          PaneAspect.layout => _layoutChanged(oldWidget),
          PaneAspect.media => updateShouldNotify(oldWidget),
        },
      );
}

typedef PaneSelection = ({String path, String? period, String? week});

PaneSelection? paneSelection(Uri? uri) => uri == null
    ? null
    : (path: uri.path, period: uri.queryParameters['period'], week: uri.queryParameters['week']);

class PaneSelectionScope extends InheritedModel<PaneSelection> {
  const PaneSelectionScope({required this.selection, required super.child, super.key});

  final PaneSelection? selection;

  static PaneSelection? selectionOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaneSelectionScope>()?.selection;

  static bool isSelected(BuildContext context, Uri uri) {
    final aspect = paneSelection(uri)!;
    return InheritedModel.inheritFrom<PaneSelectionScope>(context, aspect: aspect)?.selection ==
        aspect;
  }

  @override
  bool updateShouldNotify(PaneSelectionScope oldWidget) => selection != oldWidget.selection;

  @override
  bool updateShouldNotifyDependent(PaneSelectionScope oldWidget, Set<PaneSelection> dependencies) =>
      dependencies.any((key) => (selection == key) != (oldWidget.selection == key));
}

class PaneScope extends InheritedWidget {
  const PaneScope({
    required this.pane,
    required this.detailRoot,
    required super.child,
    this.journalSelection = false,
    this.journalContent = false,
    this.role,
    super.key,
  });

  final Pane pane;
  final bool detailRoot;
  final bool journalSelection;
  final bool journalContent;
  final PaneRole? role;

  static PaneScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaneScope>();

  @override
  bool updateShouldNotify(PaneScope oldWidget) =>
      pane != oldWidget.pane ||
      detailRoot != oldWidget.detailRoot ||
      journalSelection != oldWidget.journalSelection ||
      journalContent != oldWidget.journalContent ||
      role != oldWidget.role;
}

EdgeInsets paneInsets(EdgeInsets insets, Rect pane, Size window) => EdgeInsets.fromLTRB(
  math.max(0, insets.left - pane.left),
  math.max(0, insets.top - pane.top),
  math.max(0, insets.right - (window.width - pane.right)),
  math.max(0, insets.bottom - (window.height - pane.bottom)),
);

MediaQueryData paneMediaData(MediaQueryData media, Pane pane) => media.copyWith(
  size: pane.rect.size,
  padding: pane.padding,
  viewPadding: paneInsets(media.viewPadding, pane.rect, media.size),
  viewInsets: paneInsets(media.viewInsets, pane.rect, media.size),
  displayFeatures: const [],
);

/// The [role] pane on the pane glide: its frame travels on the displayed
/// geometry while the content lays out once on the target's ([GlideBox]).
class PaneFrame extends StatelessWidget {
  const PaneFrame({
    required this.role,
    required this.child,
    this.detailRoot = false,
    this.journalSelection = false,
    this.journalContent = false,
    this.ground,
    super.key,
  });

  /// What lies behind the content ([GlideBox.ground]).
  final Color? ground;
  final Widget child;
  final PaneRole role;
  final bool detailRoot;
  final bool journalSelection;
  final bool journalContent;

  @override
  Widget build(BuildContext context) {
    final tracker = PaneLayoutScope.trackerOf(context);
    final glide = PaneGlide.of(context);
    final pane = role.paneIn(glide.target.layout);
    final shown = role.paneIn(glide.shown.layout).rect;
    return Positioned.fromRect(
      rect: shown,
      child: GlideBox(
        size: pane.rect.size,
        // A single pane is the window: a clip there only hands native glass
        // crossing the edge mid-slide a clip mutator.
        clipBehavior: tracker.layout.mode == PaneMode.single && shown.size == pane.rect.size
            ? Clip.none
            : Clip.hardEdge,
        safe: paneInsets(tracker.media.padding, shown, tracker.media.size),
        ground: ground,
        child: MediaQuery(
          data: paneMediaData(windowMediaOf(context, tracker), pane),
          child: PaneScope(
            pane: pane,
            detailRoot: detailRoot,
            journalSelection: journalSelection,
            journalContent: journalContent,
            role: role,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => tracker.touch(role),
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                sortKey: OrdinalSortKey(role == PaneRole.leading ? 0 : 1),
                child: Stack(fit: StackFit.expand, children: [child]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a popup or notice opened from [context] keeps within
/// ([modalRegions]).
Rect modalRectOf(BuildContext context, {PaneRole? sourcePane}) {
  final layout = PaneLayoutScope.maybeTrackerOf(context)?.layout;
  final window = MediaQuery.sizeOf(context);
  if (layout == null) return Offset.zero & window;
  return modalRegions(
    layout: layout,
    source: sourcePane ?? PaneScope.maybeOf(context)?.role,
    window: window,
  ).bounds;
}

class ModalFrame extends StatelessWidget {
  const ModalFrame({
    required this.child,
    required this.region,
    this.sourcePane,
    this.frame,
    this.alignment = AlignmentDirectional.topStart,
    super.key,
  });

  final Widget child;
  final Rect region;

  /// Where [region] shows mid-glide; the content keeps the region's size,
  /// held by [alignment] and clipped to it ([GlideBox]).
  final Rect? frame;
  final AlignmentGeometry alignment;
  final PaneRole? sourcePane;

  @override
  Widget build(BuildContext context) {
    final tracker = PaneLayoutScope.maybeTrackerOf(context);
    final media = tracker == null ? MediaQuery.of(context) : windowMediaOf(context, tracker);
    final shown = frame ?? region;
    final pane = Pane(rect: region, padding: paneInsets(media.padding, region, media.size));
    return Stack(
      children: [
        Positioned.fromRect(
          rect: shown,
          child: GlideBox(
            size: region.size,
            alignment: alignment,
            clipBehavior:
                (sourcePane != null && tracker?.layout.mode == PaneMode.split) ||
                    shown.size != region.size
                ? Clip.hardEdge
                : Clip.none,
            safe: paneInsets(media.padding, shown, media.size),
            child: MediaQuery(
              data: paneMediaData(media, pane),
              child: sourcePane == null
                  ? child
                  : PaneScope(pane: pane, detailRoot: false, role: sourcePane, child: child),
            ),
          ),
        ),
      ],
    );
  }
}

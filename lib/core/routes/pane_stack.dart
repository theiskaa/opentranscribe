import 'package:opentranscribe/core/models/pane_layout.dart';

/// A pane by its place in the layout: the leading one (the sidebar in split,
/// the journal otherwise) or the detail.
enum PaneRole {
  leading,
  detail;

  Pane paneIn(PaneLayout layout) => this == leading ? layout.leading : layout.detail;
}

bool stackOnCollapse({
  required PaneMode? previousMode,
  required PaneMode mode,
  required bool settled,
  required int detailDepth,
  required bool leadingTouched,
  required bool detailTouched,
  required bool covered,
}) =>
    settled &&
    previousMode == PaneMode.split &&
    mode == PaneMode.single &&
    detailDepth == 1 &&
    leadingTouched &&
    !detailTouched &&
    !covered;

final class PaneStack {
  const PaneStack({
    this.settledMode,
    this.selection,
    this.leadingTouched = false,
    this.detailTouched = false,
  });

  final PaneMode? settledMode;
  final Object? selection;
  final bool leadingTouched;
  final bool detailTouched;

  PaneStack select(Object? key) =>
      key == selection ? this : PaneStack(settledMode: settledMode, selection: key);

  PaneStack touch(PaneRole pane) => PaneStack(
    settledMode: settledMode,
    selection: selection,
    leadingTouched: leadingTouched || pane == PaneRole.leading,
    detailTouched: detailTouched || pane == PaneRole.detail,
  );

  PaneStack consumeCollapse() => PaneStack(
    settledMode: PaneMode.single,
    selection: selection,
    leadingTouched: leadingTouched,
    detailTouched: detailTouched,
  );

  ({PaneStack stack, bool popSelection}) layout({
    required PaneMode mode,
    required bool settled,
    required int detailDepth,
    required bool covered,
    bool selectionOnTop = true,
  }) {
    final collapse = stackOnCollapse(
      previousMode: settledMode,
      mode: mode,
      settled: settled,
      detailDepth: detailDepth,
      leadingTouched: leadingTouched,
      detailTouched: detailTouched,
      covered: covered,
    );
    return (
      stack: PaneStack(
        settledMode: settled && !collapse ? mode : settledMode,
        selection: selection,
        leadingTouched: leadingTouched,
        detailTouched: detailTouched,
      ),
      popSelection: collapse && selectionOnTop,
    );
  }
}

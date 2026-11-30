import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';

bool journalColumnEnabled(PaneLayout layout) => layout.sideColumn != null;

/// The floating disc's seat at the foot of [column], above a [keyboard] that
/// covers its floor; [Rect.zero] when no seat is left.
Rect journalRecordSlot(SideColumn column, {double size = AppSizes.fab, double keyboard = 0}) {
  final floor = column.lowerSlot;
  return columnControlSlots(
        Rect.fromLTRB(
          floor.left,
          floor.top,
          floor.right,
          math.max(floor.top, floor.bottom - keyboard - AppSpacing.xl),
        ),
        [Size.square(size)],
        occlusions: column.occlusions,
        bottom: true,
      ).firstOrNull ??
      Rect.zero;
}

/// [rect], in the window's coordinates, from the origin of the pane [scope]
/// lays out in.
Rect toPaneLocal(Rect rect, PaneScope? scope) =>
    rect.shift(-(scope?.pane.rect.topLeft ?? Offset.zero));

({List<Rect> visible, Rect? overflow}) columnBarSlots(SideColumn column, int count) {
  final seats = columnControlSlots(
    column.upperSlot,
    List.filled(count, const Size.square(AppSizes.barControl)),
    occlusions: column.occlusions,
  );
  if (seats.length == count || seats.isEmpty) return (visible: seats, overflow: null);
  return (visible: seats.sublist(0, seats.length - 1), overflow: seats.last);
}

List<Rect> columnControlSlots(
  Rect slot,
  List<Size> controls, {
  List<Rect> occlusions = const [],
  bool bottom = false,
}) {
  final result = <Rect>[];
  var edge = bottom ? slot.bottom : slot.top + AppSpacing.md;
  for (final size in controls) {
    if (size.width > slot.width || size.height > slot.height) break;
    Rect seat;
    while (true) {
      seat = Rect.fromLTWH(
        slot.center.dx - size.width / 2,
        bottom ? edge - size.height : edge,
        size.width,
        size.height,
      );
      if (seat.top < slot.top || seat.bottom > slot.bottom) return result;
      final blocked = occlusions.where((rect) => rect.overlaps(seat)).toList();
      if (blocked.isEmpty) break;
      edge = bottom
          ? blocked.map((rect) => rect.top).reduce(math.min) - AppSpacing.md
          : blocked.map((rect) => rect.bottom).reduce(math.max) + AppSpacing.md;
    }
    result.add(seat);
    edge = bottom ? seat.top - AppSpacing.md : seat.bottom + AppSpacing.md;
  }
  return result;
}

class TopBarLayout extends MultiChildLayoutDelegate {
  TopBarLayout({
    required this.row,
    required this.leading,
    required this.actions,
    required this.centerTitle,
    required this.direction,
    this.titleInset = AppSpacing.xl,
  });

  final Rect row;
  final bool leading;
  final int actions;
  final bool centerTitle;
  final TextDirection direction;
  final double titleInset;

  static const leadingId = 'leading';
  static const titleId = 'title';

  @override
  void performLayout(Size size) {
    final constraints = BoxConstraints.loose(row.size);
    final sizes = <Size>[];
    if (leading) {
      sizes.add(layoutChild(leadingId, constraints));
    }
    for (var i = 0; i < actions; i++) {
      sizes.add(layoutChild(i, constraints));
    }
    var start = leading ? AppSpacing.md + sizes.first.width : titleInset;
    var end = actions == 0 ? titleInset : 0.0;
    var right = row.right;
    for (var i = actions - 1; i >= 0; i--) {
      final controlSize = sizes[i + (leading ? 1 : 0)];
      right -= AppSpacing.md + controlSize.width;
      positionChild(i, _position(right, controlSize));
      end += AppSpacing.md + controlSize.width;
    }
    if (leading) {
      final x = direction == TextDirection.rtl
          ? row.right - sizes.first.width
          : row.left + AppSpacing.md;
      positionChild(leadingId, Offset(x, row.top + (row.height - sizes.first.height) / 2));
    }
    if (hasChild(titleId)) {
      if (centerTitle) start = end = 0;
      final width = math.max(0.0, row.width - start - end);
      final titleSize = layoutChild(titleId, BoxConstraints.tight(Size(width, row.height)));
      final left = direction == TextDirection.ltr ? row.left + start : row.left + end;
      positionChild(titleId, Offset(left, row.top + (row.height - titleSize.height) / 2));
    }
  }

  Offset _position(double left, Size child) => Offset(
    direction == TextDirection.ltr ? left : row.left + row.right - left - child.width,
    row.top + (row.height - child.height) / 2,
  );

  @override
  bool shouldRelayout(TopBarLayout oldDelegate) =>
      row != oldDelegate.row ||
      leading != oldDelegate.leading ||
      actions != oldDelegate.actions ||
      centerTitle != oldDelegate.centerTitle ||
      direction != oldDelegate.direction ||
      titleInset != oldDelegate.titleInset;
}

class SideColumnGround extends StatelessWidget {
  const SideColumnGround({this.enabled = true, this.window = false, super.key});

  final bool enabled;
  final bool window;

  @override
  Widget build(BuildContext context) {
    final panes = PaneLayoutScope.maybeTrackerOf(context, PaneAspect.layout);
    final scope = PaneScope.maybeOf(context);
    final column = panes?.layout.sideColumn;
    final visible =
        enabled && panes?.reduceTransparency == true && panes?.settled == true && column != null;
    return Positioned.fromRect(
      rect: visible ? (window ? column.rect : toPaneLocal(column.rect, scope)) : Rect.zero,
      child: IgnorePointer(child: ColoredBox(color: context.theme.surface)),
    );
  }
}

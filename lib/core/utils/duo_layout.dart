import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/app_motion.dart';
import 'package:opentranscribe/core/theming/duo_theme.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';

/// Whether [signal] is settled on the Duo's inner display for [window]. Only
/// that display reports a division record, bent or flat, so no other window
/// (the cover, an iPhone of any width) can pass for it.
bool duoInnerDisplay(DisplaySignal signal, Size window) =>
    signal.supported && signal.division != null && displaySignalDescribes(signal, window);

bool duoPolishEnabled({
  required PaneLayout? layout,
  required bool innerDisplay,
  required bool regular,
  required Size window,
}) =>
    innerDisplay &&
    layout != null &&
    (layout.mode == PaneMode.split || (regular && window.width > window.height));

EdgeInsets duoFoldInsets(PaneLayout layout, PaneRole? role) {
  final fold = layout.fold;
  if (layout.mode != PaneMode.split || fold?.axis != FoldAxis.vertical) return EdgeInsets.zero;
  if (role == null) return EdgeInsets.zero;
  final pane = role.paneIn(layout).rect;
  return role == PaneRole.leading
      ? EdgeInsets.only(right: math.max(0, pane.right - fold!.rect.left))
      : EdgeInsets.only(left: math.max(0, fold!.rect.right - pane.left));
}

EdgeInsets duoDetailInsets({
  required double width,
  required EdgeInsets safe,
  required EdgeInsets fold,
  required double top,
  required double bottom,
}) {
  final left = safe.left + math.max(AppDuo.paneInset, fold.left);
  final right = safe.right + math.max(AppDuo.paneInset, fold.right);
  final available = math.max(0.0, width - left - right);
  final measure = duoContentMeasure(width, EdgeInsets.only(left: left, right: right));
  return EdgeInsets.fromLTRB(left, safe.top + top, right + available - measure, bottom);
}

({double cell, double gap}) duoWeekMetrics(double width) {
  final available = math.max(0.0, width);
  final gap = math.min(AppDuo.dayGap, available / 6);
  final cell = math.min(AppDuo.dayWidth, math.max(0.0, (available - gap * 6) / 7));
  return (cell: cell, gap: math.max(gap, (available - cell * 7) / 6));
}

double duoHeadingTop({
  required double navigationLine,
  required double navigationBaseline,
  required double headingBaseline,
}) {
  final rowHeight = math.max(AppSizes.minTarget, navigationLine + AppSpacing.sm * 2);
  final baseline = DuoTheme.pageTop + (rowHeight - navigationLine) / 2 + navigationBaseline;
  return math.max(0, baseline - headingBaseline);
}

double duoDayHeight({required double letterLine, required double numberLine}) =>
    math.max(AppDuo.dayHeight, letterLine + AppSpacing.xxs + numberLine + AppDuo.dayDotClearance);

Rect? duoDividerRect(PaneLayout layout, EdgeInsets safe) {
  final divider = layout.divider;
  if (divider == null || layout.fold != null) return null;
  final top = math.max(divider.top, safe.top);
  final bottom = math.max(top, divider.bottom);
  return Rect.fromLTRB(divider.left, top, divider.right, bottom);
}

/// Where a modal opened from [source] goes. A sheet lays out in [sheet]: the
/// source's pane in split, one side of an active fold, else the whole window.
/// A popup or notice keeps within [bounds]: the source pane inside its safe
/// edges and margins in split, else the layout's modal region.
({Rect sheet, Rect bounds}) modalRegions({
  required PaneLayout layout,
  required PaneRole? source,
  required Size window,
}) {
  if (layout.mode == PaneMode.split && source != null) {
    final pane = source.paneIn(layout);
    return (
      sheet: pane.rect,
      bounds: Rect.fromLTRB(
        pane.rect.left + pane.padding.left + AppSpacing.md,
        pane.rect.top,
        pane.rect.right - pane.padding.right - AppSpacing.md,
        pane.rect.bottom,
      ),
    );
  }
  return (sheet: layout.fold == null ? Offset.zero & window : layout.modal, bounds: layout.modal);
}

Rect duoSheetFrame({required Rect region, required EdgeInsets padding}) {
  final left = math.min(region.left + padding.left, region.right);
  final right = math.max(left, region.right - padding.right);
  final width = math.min(AppDuo.paneSheetWidth, right - left);
  return Rect.fromLTWH((left + right - width) / 2, region.top, width, region.height);
}

/// The day pill's rect at a fractional [slot], so the pill can travel between
/// days by index while its geometry follows the strip's current width.
Rect duoDaySlot({
  required double slot,
  required double width,
  required double height,
  TextDirection direction = TextDirection.ltr,
}) {
  final metrics = duoWeekMetrics(width);
  final left = slot * (metrics.cell + metrics.gap);
  return Rect.fromLTWH(
    direction == TextDirection.rtl ? width - left - metrics.cell : left,
    0,
    metrics.cell,
    height,
  );
}

({double opacity, double rise}) duoDetailVisual({
  required double progress,
  required bool incoming,
  required bool reduce,
  required AppMotion motion,
}) {
  final value = progress.clamp(0.0, 1.0);
  final fade = reduce || !incoming
      ? value
      : (value *
                motion.duoDetailEnter.inMicroseconds /
                math.max(1, motion.duoDetailFade.inMicroseconds))
            .clamp(0.0, 1.0);
  return (
    opacity: motion.duoDetailCurve.transform(fade),
    rise: reduce || !incoming
        ? 0
        : motion.duoDetailRise * (1 - motion.duoEnterCurve.transform(value)),
  );
}

T _measure<T>(
  String text, {
  required TextStyle style,
  required TextScaler scaler,
  required T Function(TextPainter painter) read,
  int? maxLines,
  double maxWidth = double.infinity,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: maxLines,
  )..layout(maxWidth: maxWidth);
  try {
    return read(painter);
  } finally {
    painter.dispose();
  }
}

({double height, double baseline}) duoTextMetrics({
  required TextStyle style,
  required TextScaler scaler,
}) => _measure(
  '0',
  style: style,
  scaler: scaler,
  read: (painter) => (
    height: painter.height,
    baseline: painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
  ),
);

Object duoDetailIdentity({
  required bool inner,
  required String entryId,
  required Uri location,
  required String? previousEntryId,
  required Uri? previousLocation,
  required Object? previousIdentity,
}) =>
    previousIdentity == null ||
        entryId != previousEntryId ||
        (!inner && location != previousLocation)
    ? location
    : previousIdentity;

typedef DuoReadingGrid = ({
  double journalTop,
  double metadataTop,
  double header,
  double stripTop,
  double bodyTop,
});

DuoReadingGrid duoReadingGrid({
  required double journalLine,
  required double metadataLine,
  required double metadataBaseline,
  required double dayHeight,
  required double playerHeight,
}) {
  final metaTop = math.max(
    DuoTheme.metadataBaseline - metadataBaseline,
    journalLine + AppSpacing.xxs,
  );
  final journalTop = math.max(0.0, metaTop - AppSpacing.xxs - journalLine);
  final header = math.max(DuoTheme.headerHeight, metaTop + metadataLine);
  final strip = math.max(DuoTheme.stripTop, header + AppSpacing.md);
  return (
    journalTop: journalTop,
    metadataTop: metaTop,
    header: header,
    stripTop: strip,
    bodyTop: math.max(
      DuoTheme.bodyTop,
      strip + math.max(dayHeight + AppSpacing.xxl, playerHeight + AppSpacing.md),
    ),
  );
}

double duoContentMeasure(double paneWidth, EdgeInsets insets) =>
    math.min(AppDuo.detailMeasure, math.max(0.0, paneWidth - insets.horizontal));

/// More characters than any row's first line holds at the narrowest glyphs,
/// so measuring a title never lays out the rest of a long transcript.
const _titleProbe = 512;

typedef DuoRowWords = ({String title, String preview});

DuoRowWords duoRowText({
  required String text,
  String? title,
  double? width,
  TextScaler scaler = TextScaler.noScaling,
}) {
  final body = text.trim();
  if (title != null && title.trim().isNotEmpty) return (title: title, preview: body);
  if (body.isEmpty) return (title: '', preview: '');
  final end = RegExp(r'[。！？]|[.!?](?:\s|$)|[\r\n]').firstMatch(body);
  var split = end == null ? body.length : end.start + (body[end.start].trim().isEmpty ? 0 : 1);
  if (width != null && width > 0) {
    final line = _measure(
      body.substring(0, math.min(split, _titleProbe)),
      style: DuoTheme.rowTitle,
      scaler: scaler,
      maxLines: 1,
      maxWidth: width,
      read: (painter) => painter
          .getLineBoundary(painter.getPositionForOffset(Offset(0, painter.preferredLineHeight / 2)))
          .end,
    );
    split = math.min(split, line);
  }
  return (title: body.substring(0, split).trim(), preview: body.substring(split).trim());
}

/// [duoRowText] remembered per row, width and text scale, so a journal laid
/// out again at a width it has shown measures no title twice. Bounded: the
/// oldest answers go first.
final class DuoRowTexts {
  DuoRowTexts({this.capacity = 1024});

  final int capacity;
  final _answers = <(String, double, TextScaler), (String, String?, DuoRowWords)>{};

  int get length => _answers.length;

  DuoRowWords of({
    required String id,
    required String text,
    required String? title,
    required double width,
    required TextScaler scaler,
  }) {
    final key = (id, width, scaler);
    final known = _answers.remove(key);
    final words = known != null && known.$1 == text && known.$2 == title
        ? known.$3
        : duoRowText(text: text, title: title, width: width, scaler: scaler);
    _answers[key] = (text, title, words);
    if (_answers.length > capacity) _answers.remove(_answers.keys.first);
    return words;
  }
}

double duoTextWidth(String text, {required TextStyle style, required TextScaler scaler}) =>
    _measure(text, style: style, scaler: scaler, read: (painter) => painter.width);

DateTime duoJournalGroup(DateTime day, DateTime now) {
  return duoJournalIsMonthly(day, now)
      ? DateTime(day.year, day.month)
      : DateTime(day.year, day.month, day.day);
}

List<DateTime?> duoJournalHeaders(List<DateTime> days, DateTime now) {
  if (days.length < 2) return List.filled(days.length, null);
  DateTime? previous;
  return [
    for (final day in days)
      () {
        final group = duoJournalGroup(day, now);
        final header = group == previous ? null : group;
        previous = group;
        return header;
      }(),
  ];
}

/// The entry player's row as it lays out: the wave beside the rate chip, the
/// chip at least [controlSize] and as tall as its [rateLine].
double duoPlayerHeight({
  required double waveHeight,
  required double controlSize,
  required double rateLine,
}) => math.max(waveHeight, math.max(controlSize, rateLine));

bool duoJournalIsMonthly(DateTime day, DateTime now) => DateTime(
  day.year,
  day.month,
  day.day,
).isBefore(DateTime(now.year, now.month, now.day - DuoTheme.recentDays));

DateTime duoJournalHeadingDay({
  required DateTime? viewed,
  required DateTime today,
  required List<DateTime> days,
  required bool takePending,
}) => viewed ?? (!takePending && days.length == 1 ? days.single : today);

/// A Duo journal section's pinned label: the month for an older [group], else
/// [todayLabel], [yesterdayLabel] or the weekday and date of [day].
String duoJournalSectionLabel({
  required DateTime day,
  required DateTime group,
  required DateTime today,
  required String locale,
  required String todayLabel,
  required String yesterdayLabel,
}) {
  if (duoJournalIsMonthly(day, today)) return DateFormat.yMMMM(locale).format(group);
  if (day == today) return todayLabel;
  if (day == DateTime(today.year, today.month, today.day - 1)) return yesterdayLabel;
  return '${DateFormat.EEEE(locale).format(day)}, ${DateFormat.MMMd(locale).format(day)}';
}

/// The Duo journal heading's date line: the full date for [today], else the
/// weekday and the month of [day].
String duoJournalHeadingDate({
  required DateTime day,
  required DateTime today,
  required String locale,
}) => day == today
    ? DateFormat.yMMMMd(locale).format(day)
    : '${DateFormat.EEEE(locale).format(day)} · ${DateFormat.yMMMM(locale).format(day)}';

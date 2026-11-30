import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/duo_theme.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';

void main() {
  setUpAll(initializeDateFormatting);

  test('journal and record headings share the sidebar text baseline as type grows', () {
    for (final scale in [1.0, 1.15, 1.3, 1.6]) {
      final line = 24 * scale;
      final baseline = 19 * scale;
      final row = line + AppSpacing.sm * 2 < AppSizes.minTarget
          ? AppSizes.minTarget
          : line + AppSpacing.sm * 2;
      final target = DuoTheme.pageTop + (row - line) / 2 + baseline;
      for (final heading in [23 * scale, 38 * scale]) {
        expect(
          duoHeadingTop(
                navigationLine: line,
                navigationBaseline: baseline,
                headingBaseline: heading,
              ) +
              heading,
          closeTo(target, 0.001),
        );
      }
    }
  });

  test('an oversized heading never receives a negative top inset', () {
    expect(duoHeadingTop(navigationLine: 60, navigationBaseline: 48, headingBaseline: 100), 0);
  });

  test('the detail measure uses the actual pane and clears its side column', () {
    for (final width in [0.0, 320.0, 540.0, 1200.0]) {
      for (final safe in [const EdgeInsets.only(left: 64), const EdgeInsets.only(right: 64)]) {
        final insets = duoDetailInsets(
          width: width,
          safe: safe,
          fold: EdgeInsets.zero,
          top: 0,
          bottom: 0,
        );
        final measure = duoContentMeasure(width, insets);
        expect(measure, inInclusiveRange(0, AppDuo.detailMeasure));
        if (width == 540) expect(measure, 428);
        if (width == 1200) expect(measure, AppDuo.detailMeasure);
      }
    }
  });

  test('the shared grid keeps the metadata baseline and clears both columns', () {
    for (final scale in [1.0, 1.3, 1.6, 2.5]) {
      final player = duoPlayerHeight(waveHeight: 40, controlSize: 44, rateLine: 16 * scale);
      final grid = duoReadingGrid(
        journalLine: 34.5 * scale,
        metadataLine: 18.2 * scale,
        metadataBaseline: 14 * scale,
        dayHeight: 56 * scale,
        playerHeight: player,
      );
      expect(grid.stripTop, greaterThanOrEqualTo(grid.header + AppSpacing.md));
      expect(grid.bodyTop, greaterThanOrEqualTo(grid.stripTop + player + AppSpacing.md));
      expect(grid.bodyTop, greaterThanOrEqualTo(grid.stripTop + 56 * scale + AppSpacing.xxl));
      if (scale == 1) {
        expect(grid.metadataTop + 14, 60);
        expect(grid.stripTop, 84);
      }
    }
  });

  test('the player the grid clears is as tall as its wave, its rate chip or the chip label', () {
    expect(duoPlayerHeight(waveHeight: 40, controlSize: 44, rateLine: 16), 44);
    expect(duoPlayerHeight(waveHeight: 40, controlSize: 44, rateLine: 52), 52);
    expect(duoPlayerHeight(waveHeight: 60, controlSize: 44, rateLine: 16), 60);
  });

  test('a phone-sized player leaves the journal body on its resting line at default text', () {
    final grid = duoReadingGrid(
      journalLine: 34.5,
      metadataLine: 18.2,
      metadataBaseline: 14,
      dayHeight: 56,
      playerHeight: duoPlayerHeight(waveHeight: 40, controlSize: 44, rateLine: 16),
    );
    expect(grid.bodyTop, DuoTheme.bodyTop);
  });

  test('rows separate the first sentence from the remaining words without duplication', () {
    expect(duoRowText(text: '  First thought. More of the day.  '), (
      title: 'First thought.',
      preview: 'More of the day.',
    ));
    expect(duoRowText(title: 'A title', text: 'The full body.'), (
      title: 'A title',
      preview: 'The full body.',
    ));
    expect(duoRowText(text: 'One short thought'), (title: 'One short thought', preview: ''));
    expect(duoRowText(text: '一つ。 次。'), (title: '一つ。', preview: '次。'));
    expect(duoRowText(text: 'First line\nSecond line'), (
      title: 'First line',
      preview: 'Second line',
    ));
    expect(duoRowText(text: ''), (title: '', preview: ''));
  });

  test('a long first sentence leaves a preview at the measured row width', () {
    const body =
        'A long thought with enough words to wrap beyond the title line and continue below.';
    final words = duoRowText(text: body, width: 160);
    expect(words.title, isNotEmpty);
    expect(words.preview, isNotEmpty);
    expect('${words.title} ${words.preview}', body);
  });

  test('the reading measure is the pane less its insets', () {
    expect(duoContentMeasure(540, const EdgeInsets.fromLTRB(28, 0, 85, 0)), 427);
  });

  test('month grouping includes an old entry made on the first of a month', () {
    expect(duoJournalIsMonthly(DateTime(2026, 11), DateTime(2026, 11, 16)), isTrue);
    expect(duoJournalIsMonthly(DateTime(2026, 11, 2), DateTime(2026, 11, 16)), isFalse);
  });

  test('one older day names the day whose duplicate section header is hidden', () {
    final today = DateTime(2026, 11, 16);
    final older = DateTime(2026, 11, 15);
    expect(
      duoJournalHeadingDay(viewed: null, today: today, days: [older], takePending: false),
      older,
    );
    expect(
      duoJournalHeadingDay(viewed: null, today: today, days: [older], takePending: true),
      today,
    );
    expect(duoJournalHeadingDay(viewed: null, today: today, days: [], takePending: false), today);
    expect(
      duoJournalHeadingDay(viewed: older, today: today, days: [today, older], takePending: false),
      older,
    );
  });

  test('a single day hides its header and older days share one header per month', () {
    final now = DateTime(2026, 11, 16);
    expect(duoJournalHeaders([], now), isEmpty);
    expect(duoJournalHeaders([now], now), [null]);
    expect(
      duoJournalHeaders([
        now,
        DateTime(2026, 11, 15),
        DateTime(2026, 11, 2),
        DateTime(2026, 11),
        DateTime(2026, 10, 31),
        DateTime(2026, 10),
        DateTime(2025, 11),
      ], now),
      [
        now,
        DateTime(2026, 11, 15),
        DateTime(2026, 11, 2),
        DateTime(2026, 11),
        DateTime(2026, 10),
        null,
        DateTime(2025, 11),
      ],
    );
  });

  test('a row title measures only its first line however long the transcript runs', () {
    final body = List.filled(4000, 'word').join(' ');
    final words = duoRowText(text: body, width: 160);
    expect(words.title, isNotEmpty);
    expect(words.title.length, lessThan(160));
    expect('${words.title} ${words.preview}', body);
  });

  test('a remembered row answers as a fresh measure would and follows an edited transcript', () {
    final rows = DuoRowTexts();
    const first = 'A long thought with enough words to wrap beyond the title line.';
    const edited = 'Short now.';
    expect(
      rows.of(id: 'a', text: first, title: null, width: 400, scaler: TextScaler.noScaling),
      duoRowText(text: first, width: 400),
    );
    expect(rows.of(id: 'a', text: edited, title: null, width: 400, scaler: TextScaler.noScaling), (
      title: 'Short now.',
      preview: '',
    ));
    expect(
      rows.of(id: 'a', text: edited, title: 'Named', width: 400, scaler: TextScaler.noScaling),
      (title: 'Named', preview: edited),
    );
  });

  test('remembered rows stay within their bound, dropping the oldest first', () {
    final rows = DuoRowTexts(capacity: 2);
    for (final id in ['a', 'b', 'c']) {
      rows.of(id: id, text: 'Words.', title: null, width: 160, scaler: TextScaler.noScaling);
    }
    expect(rows.length, 2);
  });

  test('a section names today, yesterday, an older recent day, and the month of an older one', () {
    final today = DateTime(2026, 11, 16);
    String label(DateTime day, [DateTime? group]) => duoJournalSectionLabel(
      day: day,
      group: group ?? day,
      today: today,
      locale: 'en',
      todayLabel: 'Today',
      yesterdayLabel: 'Yesterday',
    );
    expect(label(today), 'Today');
    expect(label(DateTime(2026, 11, 15)), 'Yesterday');
    expect(label(DateTime(2026, 11, 12)), 'Thursday, Nov 12');
    expect(label(DateTime(2026, 10, 20), DateTime(2026, 10)), 'October 2026');
  });

  test('the heading dates today in full and any other day by its weekday and month', () {
    final today = DateTime(2026, 11, 16);
    expect(duoJournalHeadingDate(day: today, today: today, locale: 'en'), 'November 16, 2026');
    expect(
      duoJournalHeadingDate(day: DateTime(2026, 11, 12), today: today, locale: 'en'),
      'Thursday · November 2026',
    );
  });
}

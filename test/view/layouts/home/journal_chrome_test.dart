import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/view/layouts/home/components/journal_chrome.dart';

PaneLayout layoutOf(PaneMode mode, {bool column = false}) {
  const pane = Pane(rect: Rect.zero, padding: EdgeInsets.zero);
  return PaneLayout(
    mode: mode,
    leading: pane,
    detail: pane,
    recorder: const RecorderLayout(arrangement: RecorderArrangement.column, first: Rect.zero),
    modal: Rect.zero,
    sideColumn: column
        ? const SideColumn(
            rect: Rect.zero,
            side: BarSide.right,
            upperSlot: Rect.zero,
            lowerSlot: Rect.zero,
          )
        : null,
  );
}

void main() {
  test('split and the side column carry Record in the chrome, so the journal builds none', () {
    for (final (mode, column) in [
      (PaneMode.split, false),
      (PaneMode.single, true),
      (PaneMode.split, true),
    ]) {
      expect(recordInChrome(layoutOf(mode, column: column)), isTrue);
    }
  });

  test('a single layout without a side column leaves Record to the journal', () {
    expect(recordInChrome(layoutOf(PaneMode.single)), isFalse);
  });

  test('chrome Record shows unless Done or a covering route owns its slot', () {
    for (final covered in [false, true]) {
      for (final editing in [false, true]) {
        expect(
          journalRecordVisible(
            mount: RecordMount.chrome,
            covered: covered,
            bottomSlotOccupied: editing,
          ),
          !covered && !editing,
        );
      }
    }
  });

  test('the cover shows Record on home and hides it on a detail page', () {
    for (final detail in [false, true]) {
      expect(journalRecordVisible(mount: RecordMount.chrome, cover: true, detail: detail), !detail);
    }
  });

  test('an inner detail keeps Record available when Done has released its slot', () {
    expect(journalRecordVisible(mount: RecordMount.chrome, detail: true), isTrue);
  });

  test('a phone keeps its record disc under a sheet, dialog or menu', () {
    expect(journalRecordVisible(mount: RecordMount.journal, current: () => false), isTrue);
  });

  test('a phone never asks whether its route is current, so it never rebuilds for it', () {
    expect(journalRecordVisible(mount: RecordMount.journal, current: () => fail('asked')), isTrue);
  });

  test('the Duo inner display hides the journal disc under a popup and shows it on top', () {
    for (final current in [false, true]) {
      expect(
        journalRecordVisible(mount: RecordMount.journal, inner: true, current: () => current),
        current,
      );
    }
  });
}

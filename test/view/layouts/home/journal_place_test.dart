import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/view/layouts/home/components/journal_place.dart';
import 'package:opentranscribe/view/layouts/home/components/section_tracker.dart';
import 'package:opentranscribe/view/widgets/delete_swipe.dart';

void main() {
  final jul23 = DateTime(2026, 7, 23);
  final jul22 = DateTime(2026, 7, 22);
  final jul20 = DateTime(2026, 7, 20);
  final phone = [(203.0, jul23), (600.0, jul22), (1100.0, jul20)];
  const phoneLine = 190.0;
  final duo = [(150.0, jul23), (950.0, jul22), (1950.0, jul20)];
  const duoLine = 140.0;

  test('the viewed day keeps the same share of its section across the design switch', () {
    final place = journalPlaceAt(offset: 610, line: phoneLine, starts: phone, viewed: jul22);
    final restored = journalOffsetFor(place, line: duoLine, starts: duo)!;

    expect(place.day, jul22);
    expect(restored, 950 + 0.4 * 1000 - duoLine);
    expect(viewedDayAt(restored, duoLine, duo, jul22), jul22);
  });

  test('the last day keeps the distance the reading line has passed its label', () {
    final place = journalPlaceAt(offset: 1000, line: phoneLine, starts: phone, viewed: jul20);
    final restored = journalOffsetFor(place, line: duoLine, starts: duo)!;

    expect(restored, 1950 + 90 - duoLine);
    expect(viewedDayAt(restored, duoLine, duo, jul20), jul20);
  });

  test('a journal at its top stays at its top', () {
    final place = journalPlaceAt(offset: 0, line: phoneLine, starts: phone, viewed: null);

    expect(journalOffsetFor(place, line: duoLine, starts: duo), 0);
  });

  test('an offset above the first label never carries past it', () {
    final place = journalPlaceAt(offset: 8, line: phoneLine, starts: phone, viewed: null);

    expect(journalOffsetFor(place, line: duoLine, starts: duo), 8);
    expect(journalOffsetFor(place, line: duoLine, starts: [(144.0, jul23)]), 4);
  });

  test('a day held just short of its label comes back on the same side of it', () {
    final place = journalPlaceAt(offset: 405, line: phoneLine, starts: phone, viewed: jul22);
    final restored = journalOffsetFor(place, line: duoLine, starts: duo)!;

    expect(place.into, -5);
    expect(viewedDayAt(restored, duoLine, duo, jul22), jul22);
  });

  test('a place whose day is gone from the new layout restores nothing', () {
    final place = journalPlaceAt(offset: 610, line: phoneLine, starts: phone, viewed: jul22);

    expect(journalOffsetFor(place, line: duoLine, starts: [(150.0, jul23)]), isNull);
  });

  test('a remounted row holding the open slot comes back open, every other closed', () {
    expect(revealAtMount(openId: 'a', id: 'a'), 1);
    expect(revealAtMount(openId: 'a', id: 'b'), 0);
    expect(revealAtMount(openId: null, id: 'a'), 0);
  });
}

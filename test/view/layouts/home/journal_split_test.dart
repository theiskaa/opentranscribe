import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/view/layouts/home/components/journal_split.dart';

void main() {
  test('the journal stays on stage under a detail still rising and as one leaves', () {
    for (final status in [AnimationStatus.forward, AnimationStatus.reverse]) {
      expect(journalHidden(covered: true, entrance: status), isFalse);
    }
    expect(journalHidden(covered: true, entrance: AnimationStatus.dismissed), isFalse);
    expect(journalHidden(covered: true, entrance: AnimationStatus.completed), isTrue);
  });

  test('the journal never hides without a detail over it', () {
    for (final status in [null, ...AnimationStatus.values]) {
      expect(journalHidden(covered: false, entrance: status), isFalse);
    }
    expect(journalHidden(covered: true, entrance: null), isTrue);
  });

  test('a hidden journal keeps the media it last showed with', () {
    const held = MediaQueryData(size: Size(400, 800));
    const live = MediaQueryData(size: Size(560, 800));
    expect(journalMedia(hidden: true, live: live, held: held), held);
    expect(journalMedia(hidden: false, live: live, held: held), live);
    expect(journalMedia(hidden: true, live: live, held: null), live);
  });
}

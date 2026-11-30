import 'package:flutter_test/flutter_test.dart';

import 'package:opentranscribe/view/layouts/home/screens/home_screen.dart';

void main() {
  test('an arrival unfolds from nothing only in the build it arrived in', () {
    expect(arrivalStart(fresh: true), 0);
    expect(arrivalStart(fresh: false), 1);
  });
}

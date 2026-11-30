import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _delegate = RegExp(r'class \w+ extends SliverPersistentHeaderDelegate \{');
final _build = RegExp(
  r'Widget build\(\s*BuildContext context,\s*double shrinkOffset,\s*bool overlapsContent,?\s*\)',
);

String _classBody(String source, int start) {
  final open = source.indexOf('{', start);
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    if (source[i] == '{') depth++;
    if (source[i] == '}' && --depth == 0) return source.substring(open, i + 1);
  }
  return source.substring(open);
}

String _buildBody(String body) {
  final signature = _build.firstMatch(body);
  if (signature == null) return '';
  final rest = body.substring(signature.end);
  final next = rest.indexOf('@override');
  return next < 0 ? rest : rest.substring(0, next);
}

void main() {
  test('a sliver header delegate hands its context to nothing, since it builds during layout '
      'where a theme read asserts and the whole scroll view fails to lay out', () {
    final builds = <String, String>{};
    for (final root in ['lib', 'packages/transcriber/lib', 'packages/reflections/lib']) {
      final files = Directory(
        root,
      ).listSync(recursive: true).whereType<File>().where((file) => file.path.endsWith('.dart'));
      for (final file in files) {
        final source = file.readAsStringSync();
        for (final match in _delegate.allMatches(source)) {
          builds['${file.path}:${match.group(0)}'] = _buildBody(_classBody(source, match.start));
        }
      }
    }

    expect(builds, isNotEmpty);
    expect(builds.values, everyElement(isNot(contains('context'))), reason: builds.keys.join('\n'));
  });
}

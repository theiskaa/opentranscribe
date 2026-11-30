import 'package:opentranscribe/view/widgets/reflow_anchor.dart';

typedef FakeLine = ({int start, int end, double top, double height});

/// Laid-out text as a list of lines, each holding the characters from its
/// start up to its end.
class FakeReflowText implements ReflowText {
  const FakeReflowText(this.lines);

  final List<FakeLine> lines;

  @override
  double get height => lines.isEmpty ? 0 : lines.last.top + lines.last.height;

  @override
  int lineStartAt(double top) =>
      lines.firstWhere((line) => top < line.top + line.height, orElse: () => lines.last).start;

  @override
  ReflowLine lineOf(int character) {
    final line = lines.firstWhere(
      (line) => character < line.end || (line.start == line.end && character == line.start),
      orElse: () => lines.last,
    );
    return (top: line.top, height: line.height);
  }
}

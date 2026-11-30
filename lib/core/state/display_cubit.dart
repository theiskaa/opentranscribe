import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/utils/display_regions.dart';

/// The display as the pane layout needs it: the latest signal, and the width
/// the journal pane keeps beside a detail.
@immutable
final class DisplayState {
  const DisplayState({required this.signal, this.closedContentWidth = AppDuo.closedContentWidth});

  final DisplaySignal signal;

  /// The token until the closed device's window is seen, then that window's
  /// content width, so the leading pane matches the real cover after one
  /// fold. Held in memory only.
  final double closedContentWidth;

  @override
  bool operator ==(Object other) =>
      other is DisplayState &&
      other.signal == signal &&
      other.closedContentWidth == closedContentWidth;

  @override
  int get hashCode => Object.hash(signal, closedContentWidth);
}

/// Mirrors [DisplayRegionsMonitor] for the pane layout.
class DisplayCubit extends Cubit<DisplayState> {
  DisplayCubit({required DisplayRegionsMonitor monitor})
    : super(_next(const DisplayState(signal: DisplaySignal.unsupported), monitor.current)) {
    _sub = monitor.changes.listen((signal) {
      emit(_next(state, signal));
    });
  }

  late final StreamSubscription<DisplaySignal> _sub;

  static DisplayState _next(DisplayState previous, DisplaySignal signal) => DisplayState(
    signal: signal,
    closedContentWidth: closedContentWidthOf(signal) ?? previous.closedContentWidth,
  );

  @override
  Future<void> close() async {
    await _sub.cancel();
    return super.close();
  }
}

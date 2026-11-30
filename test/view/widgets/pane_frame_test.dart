import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/models/display_signal.dart';
import 'package:opentranscribe/core/routes/app_router.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/routes/routes.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/utils/pane_geometry.dart';
import 'package:opentranscribe/view/widgets/app_top_bar.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';

import '../../support/display_fixtures.dart';
import '../../support/fake_display_channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('record roots and nested pages retain Back while sidebar destinations omit it', () {
    final router = AppRouter(onboardingDone: () => true).config;
    final signal = DisplayWire.decode(DisplayWire.flatWide);
    final layout = paneLayoutFor(
      PaneInputs(
        size: signal.size,
        padding: signal.padding,
        signal: signal,
        bodySize: 17,
        closedContentWidth: AppDuo.closedContentWidth,
      ),
    );
    final tracker = PaneTracker();
    final home = router.configuration.findMatch(Uri.parse(Routes.home));
    final entry = router.configuration.findMatch(Uri.parse('/entry/a'));
    for (final path in [
      '/entry/a',
      Routes.reflections,
      '${Routes.reflections}?week=2026-11-09',
      '${Routes.reflections}?period=weekly&week=2026-11-09',
      Routes.settingsModels,
      Routes.settingsAppearance,
      Routes.settingsCache,
      Routes.settingsBackup,
      Routes.settingsNotifications,
    ]) {
      final page = router.configuration.findMatch(Uri.parse(path));
      for (final base in [null, home, entry]) {
        final matches = base == null
            ? page
            : base.push(
                ImperativeRouteMatch(
                  pageKey: ValueKey('push-$path'),
                  matches: page,
                  completer: Completer<Object?>(),
                ),
              );
        tracker.update(
          layout: layout,
          media: MediaQueryData(size: signal.size, padding: signal.padding),
          settled: true,
          supported: true,
          cover: false,
          matches: matches,
          selectionOnTop: true,
        );
        final topKey = matches.matches.last.pageKey;
        for (final mode in [null, PaneMode.single, PaneMode.split]) {
          expect(
            panePageShowsBack(
              mode: mode,
              journalSelection: path == '/entry/a',
              detailRoot: tracker.detailKeys.firstOrNull == topKey,
              canPop: matches.matches.length > 1,
            ),
            mode != PaneMode.split ||
                tracker.detailKeys.firstOrNull != topKey ||
                path == '/entry/a',
            reason: '$path over ${base?.uri} in $mode',
          );
        }
        if (base != null) {
          expect(matches.remove(matches.matches.last), base);
        }
      }
    }
    tracker.dispose();
    router.dispose();
  });

  test('a split popup lays out over the full height of its pane above the window bottom inset', () {
    for (final wire in [DisplayWire.flatWide, DisplayWire.bookWide]) {
      final signal = DisplayWire.decode(wire);
      final layout = paneLayoutFor(
        PaneInputs(
          size: signal.size,
          padding: signal.padding,
          signal: signal,
          bodySize: 17,
          closedContentWidth: AppDuo.closedContentWidth,
        ),
      );
      for (final source in PaneRole.values) {
        final rect = modalRegions(layout: layout, source: source, window: signal.size).bounds;
        final media = paneMediaData(
          MediaQueryData(size: signal.size, padding: signal.padding),
          Pane(rect: rect, padding: paneInsets(signal.padding, rect, signal.size)),
        );
        expect(media.size.height, source.paneIn(layout).rect.height);
        expect(media.padding.bottom, signal.padding.bottom);
      }
    }
  });

  test('settling notifies the tracker and scope even when geometry stays unchanged', () {
    final tracker = PaneTracker();
    final layout = paneLayoutFor(
      const PaneInputs(
        size: iphoneSize,
        padding: iphonePadding,
        signal: DisplaySignal.unsupported,
        bodySize: 17,
        closedContentWidth: 382,
      ),
    );
    var notifications = 0;
    tracker.addListener(() => notifications++);
    PaneLayoutScope? before;
    for (final settled in [false, true]) {
      tracker.update(
        layout: layout,
        media: iphoneMedia,
        settled: settled,
        supported: true,
        cover: false,
        matches: RouteMatchList.empty,
        selectionOnTop: false,
      );
      final scope = PaneLayoutScope(tracker: tracker, child: const SizedBox());
      if (before == null) {
        before = scope;
      } else {
        expect(scope.settled, isTrue);
        expect(scope.updateShouldNotify(before), isTrue);
      }
    }
    expect(notifications, 2);
    tracker.dispose();
  });

  test('unchanged route and geometry values do not notify tracker listeners', () {
    final tracker = PaneTracker();
    final layout = paneLayoutFor(
      const PaneInputs(
        size: iphoneSize,
        padding: iphonePadding,
        signal: DisplaySignal.unsupported,
        bodySize: 17,
        closedContentWidth: 382,
      ),
    );
    var notifications = 0;
    tracker.addListener(() => notifications++);
    for (var i = 0; i < 2; i++) {
      tracker.update(
        layout: layout,
        media: iphoneMedia,
        settled: true,
        supported: false,
        cover: false,
        matches: RouteMatchList.empty,
        selectionOnTop: false,
      );
    }
    expect(notifications, 1);
    tracker.dispose();
  });

  test('equal geometry snapshots do not notify after a route selection changes', () {
    final tracker = PaneTracker()
      ..layout = paneLayoutFor(
        const PaneInputs(
          size: iphoneSize,
          padding: iphonePadding,
          signal: DisplaySignal.unsupported,
          bodySize: 17,
          closedContentWidth: 382,
        ),
      )
      ..media = iphoneMedia;
    final before = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    tracker.selection = Uri(path: '/entry/a');
    final after = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    expect(after.updateShouldNotify(before), isFalse);
    tracker.dispose();
  });

  test('geometry snapshots notify when a safe inset changes', () {
    final tracker = PaneTracker()
      ..layout = paneLayoutFor(
        const PaneInputs(
          size: iphoneSize,
          padding: iphonePadding,
          signal: DisplaySignal.unsupported,
          bodySize: 17,
          closedContentWidth: 382,
        ),
      )
      ..media = iphoneMedia;
    final before = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    tracker.media = iphoneMedia.copyWith(padding: EdgeInsets.zero);
    final after = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    expect(after.updateShouldNotify(before), isTrue);
    tracker.dispose();
  });

  test('a keyboard inset alone notifies neither the scope nor the tracker', () {
    final tracker = PaneTracker();
    final layout = paneLayoutFor(
      const PaneInputs(
        size: iphoneSize,
        padding: iphonePadding,
        signal: DisplaySignal.unsupported,
        bodySize: 17,
        closedContentWidth: 382,
      ),
    );
    var notifications = 0;
    tracker.addListener(() => notifications++);
    PaneLayoutScope? before;
    for (final keyboard in [0.0, 120.0, 336.0]) {
      tracker.update(
        layout: layout,
        media: iphoneMedia.copyWith(viewInsets: EdgeInsets.only(bottom: keyboard)),
        settled: true,
        supported: false,
        cover: false,
        matches: RouteMatchList.empty,
        selectionOnTop: false,
      );
      final scope = PaneLayoutScope(tracker: tracker, child: const SizedBox());
      if (before != null) expect(scope.updateShouldNotify(before), isFalse);
      before = scope;
    }
    expect(notifications, 1);
    expect(tracker.media.viewInsets.bottom, 336);
    tracker.dispose();
  });

  test('a safe inset change reaches media dependents but not mode or Duo flag dependents', () {
    final tracker = PaneTracker()
      ..layout = paneLayoutFor(
        const PaneInputs(
          size: iphoneSize,
          padding: iphonePadding,
          signal: DisplaySignal.unsupported,
          bodySize: 17,
          closedContentWidth: 382,
        ),
      )
      ..media = iphoneMedia;
    final before = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    tracker.media = iphoneMedia.copyWith(padding: EdgeInsets.zero);
    final after = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.media}), isTrue);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.layout}), isFalse);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.mode}), isFalse);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.duoPolish}), isFalse);
    tracker.dispose();
  });

  test('settling reaches layout dependents while a phone stays off the Duo flag', () {
    final tracker = PaneTracker()
      ..layout = paneLayoutFor(
        const PaneInputs(
          size: iphoneSize,
          padding: iphonePadding,
          signal: DisplaySignal.unsupported,
          bodySize: 17,
          closedContentWidth: 382,
        ),
      )
      ..media = iphoneMedia;
    final before = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    tracker.settled = true;
    final after = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    expect(after.duoPolish, isFalse);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.layout}), isTrue);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.duoPolish}), isFalse);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.mode}), isFalse);
    tracker.dispose();
  });

  test('unfolding into split reaches mode and Duo flag dependents', () {
    final signal = DisplayWire.decode(DisplayWire.flatWide);
    final tracker = PaneTracker()
      ..layout = paneLayoutFor(
        const PaneInputs(
          size: iphoneSize,
          padding: iphonePadding,
          signal: DisplaySignal.unsupported,
          bodySize: 17,
          closedContentWidth: 382,
        ),
      )
      ..media = iphoneMedia;
    final before = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    tracker
      ..layout = paneLayoutFor(
        PaneInputs(
          size: signal.size,
          padding: signal.padding,
          signal: signal,
          bodySize: 17,
          closedContentWidth: AppDuo.closedContentWidth,
        ),
      )
      ..media = MediaQueryData(size: signal.size, padding: signal.padding)
      ..supported = true
      ..regular = true
      ..innerDisplay = true;
    final after = PaneLayoutScope(tracker: tracker, child: const SizedBox());
    expect(after.duoPolish, isTrue);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.mode}), isTrue);
    expect(after.updateShouldNotifyDependent(before, {PaneAspect.duoPolish}), isTrue);
    tracker.dispose();
  });

  test('selection changes notify only rows whose own selected value changes', () {
    final a = paneSelection(Uri(path: '/entry/a'))!;
    final b = paneSelection(Uri(path: '/entry/b'))!;
    final c = paneSelection(Uri(path: '/entry/c'))!;
    final before = PaneSelectionScope(selection: a, child: const SizedBox());
    final after = PaneSelectionScope(selection: b, child: const SizedBox());
    expect(after.updateShouldNotifyDependent(before, {a}), isTrue);
    expect(after.updateShouldNotifyDependent(before, {b}), isTrue);
    expect(after.updateShouldNotifyDependent(before, {c}), isFalse);
  });

  test('rows on a single pane do not receive selection notifications', () {
    const before = PaneSelectionScope(selection: null, child: SizedBox());
    const after = PaneSelectionScope(selection: null, child: SizedBox());
    expect(after.updateShouldNotify(before), isFalse);
  });

  test('selection ignores query order and unrelated entry parameters', () {
    expect(
      paneSelection(Uri.parse('/reflections?period=weekly&week=2026-11-09')),
      paneSelection(Uri.parse('/reflections?week=2026-11-09&period=weekly')),
    );
    expect(paneSelection(Uri.parse('/entry/a?other=value')), paneSelection(Uri(path: '/entry/a')));
  });

  test('a full window pane leaves a regular iPhone media query intact', () {
    final pane = Pane(rect: Offset.zero & iphoneSize, padding: iphonePadding);
    expect(paneMediaData(iphoneMedia, pane), iphoneMedia);
  });

  test('the journal receives only the safe edges it touches', () {
    const media = MediaQueryData(size: wideSize, padding: widePadding, viewPadding: widePadding);
    const pane = Pane(rect: Rect.fromLTWH(0, 0, 382, 669), padding: EdgeInsets.only(bottom: 34));
    final local = paneMediaData(media, pane);
    expect(local.size, pane.rect.size);
    expect(local.padding, pane.padding);
    expect(local.viewPadding, pane.padding);
  });

  test('the detail keeps its right column and a keyboard in its own coordinates', () {
    const media = MediaQueryData(
      size: wideSize,
      padding: widePadding,
      viewPadding: widePadding,
      viewInsets: EdgeInsets.only(bottom: 300),
    );
    const pane = Pane(rect: Rect.fromLTRB(496, 0, 951, 669), padding: widePadding);
    final local = paneMediaData(media, pane);
    expect(local.viewInsets.bottom, 300);
    expect(local.padding, widePadding);
  });

  test('an upper modal half sees only the part of a keyboard it overlaps', () {
    final insets = paneInsets(
      const EdgeInsets.only(bottom: 400),
      const Rect.fromLTWH(0, 0, 669, 456),
      tallSize,
    );
    expect(insets, EdgeInsets.zero);
  });
}

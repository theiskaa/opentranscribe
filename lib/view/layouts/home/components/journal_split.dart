import 'package:flutter/widgets.dart';
import 'package:liquid/liquid.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/pane_stack.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/view/layouts/home/components/home_menu.dart';
import 'package:opentranscribe/view/layouts/home/components/journal_chrome.dart';
import 'package:opentranscribe/view/widgets/duo_style.dart';
import 'package:opentranscribe/view/widgets/glass_fab.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';
import 'package:opentranscribe/view/widgets/pane_glide.dart';

/// Whether the journal leaves the stage: once a detail covers its pane in
/// split and the detail's [entrance] has finished, so the pane never dips to
/// empty under a detail still fading in, and is back as one leaves.
bool journalHidden({required bool covered, required AnimationStatus? entrance}) =>
    covered && (entrance == null || entrance == AnimationStatus.completed);

/// What a hidden journal lays out with: the [held] media it last showed with,
/// so a pane resizing behind a detail never lays the whole journal out again.
MediaQueryData journalMedia({
  required bool hidden,
  required MediaQueryData live,
  required MediaQueryData? held,
}) => hidden ? held ?? live : live;

class JournalSplit extends StatelessWidget {
  const JournalSplit({required this.journal, super.key});

  final Widget journal;

  @override
  Widget build(BuildContext context) {
    final panes = PaneLayoutScope.trackerOf(context);
    final glide = PaneGlide.of(context);
    final layout = glide.target.layout;
    final shown = glide.shown.layout;
    final split = layout.mode == PaneMode.split;
    final inner = duoInnerOf(context);
    return ColoredBox(
      color: context.theme.background,
      child: Stack(
        children: [
          // The sidebar's ground fills its travelling frame; the menu on it
          // keeps the target width.
          Positioned.fromRect(
            rect: split ? shown.leading.rect : Rect.zero,
            child: ColoredBox(color: context.theme.duo.surfaceGrouped),
          ),
          PaneFrame(
            role: PaneRole.leading,
            ground: split ? context.theme.duo.surfaceGrouped : null,
            // Built only in split: offstage it would still mount its native
            // views, load its assets and take hardware focus.
            child: split
                ? Padding(
                    padding: inner ? duoFoldInsets(layout, PaneRole.leading) : EdgeInsets.zero,
                    child: LiquidRouteVisibility(
                      covered: panes.covered,
                      child: const SafeArea(child: HomeMenu(sidebar: true)),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          PaneFrame(
            role: split ? PaneRole.detail : PaneRole.leading,
            journalContent: true,
            ground: context.theme.screens.home,
            child: _JournalStage(covered: split && panes.detailKeys.isNotEmpty, child: journal),
          ),
          Positioned.fromRect(
            rect: (inner ? duoDividerRect(shown, panes.media.padding) : shown.divider) ?? Rect.zero,
            child: ColoredBox(
              color: inner ? context.theme.duo.separator : context.theme.surfaceBorder,
            ),
          ),
          if (!recordInChrome(layout))
            GlassFabPosition(
              home: true,
              child: Offstage(
                offstage: !journalRecordVisible(
                  mount: RecordMount.journal,
                  inner: inner,
                  current: () => ModalRoute.isCurrentOf(context) ?? true,
                ),
                child: const JournalRecordButton(),
              ),
            ),
        ],
      ),
    );
  }
}

/// The journal behind a detail ([journalHidden]): on stage until the detail
/// has risen over it, and held at its last media while away.
class _JournalStage extends StatefulWidget {
  const _JournalStage({required this.covered, required this.child});

  final bool covered;
  final Widget child;

  @override
  State<_JournalStage> createState() => _JournalStageState();
}

class _JournalStageState extends State<_JournalStage> {
  Animation<double>? _entrance;
  MediaQueryData? _held;

  bool get _hidden => journalHidden(covered: widget.covered, entrance: _entrance?.status);

  void _remember() {
    if (!_hidden) _held = MediaQuery.of(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The route above home drives home's secondary animation: a detail's own.
    final entrance = ModalRoute.of(context)?.secondaryAnimation;
    if (entrance != _entrance) {
      _entrance?.removeStatusListener(_entranceChanged);
      _entrance = entrance?..addStatusListener(_entranceChanged);
    }
    _remember();
  }

  @override
  void didUpdateWidget(_JournalStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _remember();
  }

  void _entranceChanged(AnimationStatus status) {
    if (mounted) setState(_remember);
  }

  @override
  void dispose() {
    _entrance?.removeStatusListener(_entranceChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hidden = _hidden;
    final media = journalMedia(hidden: hidden, live: MediaQuery.of(context), held: _held);
    return Offstage(
      offstage: hidden,
      child: GlideBox(
        size: media.size,
        child: MediaQuery(data: media, child: widget.child),
      ),
    );
  }
}

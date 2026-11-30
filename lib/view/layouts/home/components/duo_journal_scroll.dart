import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'package:opentranscribe/core/state/home_cubit.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/duo_theme.dart';
import 'package:opentranscribe/core/theming/type_scale.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/l10n/generated/app_localizations.dart';
import 'package:opentranscribe/view/widgets/batch_progress_label.dart';
import 'package:opentranscribe/view/widgets/formatting.dart';
import 'package:opentranscribe/view/widgets/rolling_text.dart';

/// The Duo journal's heading: the viewed day's title over its date line, both
/// rolling in [direction] as the day changes.
class DuoHomeHeading extends StatelessWidget {
  const DuoHomeHeading({required this.day, required this.direction, required this.grid, super.key});

  final DateTime day;
  final int direction;
  final DuoReadingGrid grid;

  @override
  Widget build(BuildContext context) {
    final today = localDayOf(DateTime.now());
    final locale = localeTag(context);
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned(
            top: grid.journalTop,
            left: 0,
            right: 0,
            child: RollingText(
              text: day == today
                  ? AppLocalizations.of(context)!.duoJournalToday
                  : DateFormat.MMMMd(locale).format(day),
              direction: direction,
              style: AppType.digits(DuoTheme.journalTitle).copyWith(color: context.theme.text),
            ),
          ),
          Positioned(
            top: grid.metadataTop,
            left: 0,
            right: 0,
            child: BatchProgressLine(
              select: (passes) => passes.take,
              fallback: duoJournalHeadingDate(day: day, today: today, locale: locale),
              direction: direction,
              style: AppType.digits(DuoTheme.metadata),
            ),
          ),
        ],
      ),
    );
  }
}

/// One day's slice of the journal: what precedes its title (departing ghosts,
/// its reflection cards) and what follows it (the take's slot, its rows).
typedef JournalDaySlice = ({DateTime day, List<Widget> before, List<Widget> after});

/// A day of the Duo journal. A [group] opens a pinned section under its
/// label; a day without one continues the section above.
class DuoJournalSection {
  const DuoJournalSection({required this.slice, required this.group, required this.labelKey});

  final JournalDaySlice slice;
  final DateTime? group;
  final GlobalKey labelKey;
}

/// The Duo journal: each section's label pinned while its days scroll under it.
class DuoJournalScroll extends StatelessWidget {
  const DuoJournalScroll({
    required this.controller,
    required this.top,
    required this.bottom,
    required this.sides,
    required this.leading,
    required this.sections,
    required this.trailing,
    super.key,
  });

  final ScrollController controller;
  final double top;
  final double bottom;
  final EdgeInsets sides;
  final List<Widget> leading;
  final List<DuoJournalSection> sections;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final height =
        duoTextMetrics(style: DuoTheme.section, scaler: MediaQuery.textScalerOf(context)).height +
        AppSpacing.sm;
    final slivers = <Widget>[];
    var group = <Widget>[for (final child in leading) _DuoBox(child: child)];
    Key groupKey = const ValueKey('leading');
    for (final section in sections) {
      group.addAll(section.slice.before.map((child) => _DuoBox(child: child)));
      final label = SizedBox.shrink(key: section.labelKey);
      if (section.group case final opened?) {
        if (group.isNotEmpty) slivers.add(SliverMainAxisGroup(key: groupKey, slivers: group));
        groupKey = ValueKey(opened);
        group = [
          SliverToBoxAdapter(child: label),
          SliverPersistentHeader(
            pinned: true,
            delegate: _DuoDayHeader(day: section.slice.day, group: opened, height: height),
          ),
        ];
      } else {
        group.add(SliverToBoxAdapter(child: label));
      }
      group.addAll(section.slice.after.map((child) => _DuoBox(child: child)));
    }
    group.addAll(trailing.map((child) => _DuoBox(child: child)));
    if (group.isNotEmpty) slivers.add(SliverMainAxisGroup(key: groupKey, slivers: group));
    return CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      scrollCacheExtent: const ScrollCacheExtent.pixels(1e5),
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: top)),
        SliverPadding(
          padding: sides,
          sliver: SliverMainAxisGroup(slivers: slivers),
        ),
        SliverToBoxAdapter(child: SizedBox(height: bottom)),
      ],
    );
  }
}

/// One journal child as a sliver, keyed as the child is so a section above
/// changing never re-inflates it at a shifted index.
class _DuoBox extends StatelessWidget {
  _DuoBox({required this.child}) : super(key: child.key);

  final Widget child;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(child: child);
}

class _DuoDayHeader extends SliverPersistentHeaderDelegate {
  _DuoDayHeader({required this.day, required this.group, required this.height});

  final DateTime day;
  final DateTime group;
  final double height;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  // A widget of its own: the delegate builds during layout, where the theme's
  // provider select asserts and the whole journal fails to lay out.
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      _DuoDayLabel(day: day, group: group);

  @override
  bool shouldRebuild(_DuoDayHeader oldDelegate) =>
      day != oldDelegate.day || group != oldDelegate.group || height != oldDelegate.height;
}

class _DuoDayLabel extends StatelessWidget {
  const _DuoDayLabel({required this.day, required this.group});

  final DateTime day;
  final DateTime group;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = duoJournalSectionLabel(
      day: day,
      group: group,
      today: localDayOf(DateTime.now()),
      locale: localeTag(context),
      todayLabel: l10n.duoJournalToday,
      yesterdayLabel: l10n.duoJournalYesterday,
    );
    return ColoredBox(
      color: context.theme.screens.home,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDuo.paneInset),
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: Text(label, style: DuoTheme.section.copyWith(color: context.theme.textSecondary)),
        ),
      ),
    );
  }
}

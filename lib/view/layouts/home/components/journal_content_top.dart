import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/view/layouts/home/components/week_calendar.dart';
import 'package:opentranscribe/view/widgets/app_top_bar.dart';
import 'package:opentranscribe/view/widgets/duo_style.dart';

/// The journal's reading line: where its first row rests and a revealed row
/// lands, past the chrome and its fade. On the Duo journal it is the reading
/// grid's body line; pass [grid] when it is already measured.
double journalContentTopOf(BuildContext context, {DuoReadingGrid? grid}) {
  if (duoJournalOf(context)) {
    final reading = grid ?? duoReadingGridOf(context);
    return MediaQuery.paddingOf(context).top +
        duoJournalTopInsetOf(context, reading) +
        reading.bodyTop;
  }
  return AppTopBar.largeHeightOf(context) +
      AppSpacing.md +
      WeekCalendar.heightOf(context) +
      context.theme.topBar.fadeTail;
}

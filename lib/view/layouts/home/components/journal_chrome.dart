import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/routes/routes.dart';
import 'package:opentranscribe/core/routes/pane_observer.dart';
import 'package:opentranscribe/core/state/entries_cubit.dart';
import 'package:opentranscribe/core/utils/haptics.dart';
import 'package:opentranscribe/view/layouts/home/components/record_fab.dart';
import 'package:opentranscribe/view/widgets/glass_fab.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';
import 'package:opentranscribe/view/widgets/side_column.dart';

/// Where a record disc is mounted: the window's chrome above every page, or
/// the journal's own pane.
enum RecordMount { chrome, journal }

/// Whether [layout] carries the record disc in the chrome: split and the side
/// column do; elsewhere only the journal builds one, so no hidden native view
/// or focus target waits at the other mount.
bool recordInChrome(PaneLayout layout) =>
    layout.mode == PaneMode.split || journalColumnEnabled(layout);

/// Whether the record disc built at [mount] shows. The chrome's yields to a
/// covering route, to Done and to a cover detail; the journal's hides under a
/// popup only on the Duo's inner display, so a phone never asks for [current].
bool journalRecordVisible({
  required RecordMount mount,
  bool covered = false,
  bool bottomSlotOccupied = false,
  bool cover = false,
  bool detail = false,
  bool inner = false,
  bool Function()? current,
}) => switch (mount) {
  RecordMount.chrome => !covered && !bottomSlotOccupied && !(cover && detail),
  RecordMount.journal => !inner || (current?.call() ?? true),
};

/// Opens the recorder. Home follows the entries reload through its listener;
/// the take itself lands later, and the recorder reloads home then.
void openRecorder(BuildContext context) {
  Haptics.medium();
  final entries = context.read<EntriesCubit>();
  context.pushNamed(Routes.recordName).then((_) => entries.load());
}

class JournalChrome extends StatelessWidget {
  const JournalChrome({required this.observer, super.key});

  final PaneObserver observer;

  @override
  Widget build(BuildContext context) {
    final panes = PaneLayoutScope.trackerOf(context, PaneAspect.layout);
    if (!recordInChrome(panes.layout)) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: observer,
      builder: (context, child) => Stack(
        children: [
          GlassFabPosition(
            home: true,
            child: Offstage(
              offstage: !journalRecordVisible(
                mount: RecordMount.chrome,
                covered: observer.chromeCovered,
                cover: panes.cover,
                detail: observer.selectionOnTop,
                bottomSlotOccupied: observer.bottomSlotOccupied,
              ),
              child: const JournalRecordButton(),
            ),
          ),
        ],
      ),
    );
  }
}

class JournalRecordButton extends StatelessWidget {
  const JournalRecordButton({super.key});

  @override
  Widget build(BuildContext context) => RecordFab(onTap: () => openRecorder(context));
}

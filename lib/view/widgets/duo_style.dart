import 'package:flutter/widgets.dart';

import 'package:opentranscribe/core/utils/duo_layout.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/app_theme.dart';
import 'package:opentranscribe/core/theming/duo_theme.dart';
import 'package:opentranscribe/core/theming/type_scale.dart';
import 'package:opentranscribe/core/models/pane_layout.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';

bool _innerOf(PaneLayoutScope? scope) => scope?.duoPolish ?? false;

bool duoInnerOf(BuildContext context) =>
    _innerOf(InheritedModel.inheritFrom<PaneLayoutScope>(context, aspect: PaneAspect.duoPolish));

/// [duoInnerOf] without a dependency, for a callback or a one-off read.
bool duoInnerNow(BuildContext context) =>
    _innerOf(context.getInheritedWidgetOfExactType<PaneLayoutScope>());

bool duoJournalOf(BuildContext context) =>
    duoInnerOf(context) && PaneScope.maybeOf(context)?.journalContent == true;

double duoHeadingTopOf(BuildContext context, TextStyle heading, {double offset = 0}) {
  final scaler = MediaQuery.textScalerOf(context);
  final navigation = duoTextMetrics(
    style: AppType.body.copyWith(fontWeight: FontWeight.w600),
    scaler: scaler,
  );
  return duoHeadingTop(
    navigationLine: navigation.height,
    navigationBaseline: navigation.baseline,
    headingBaseline: offset + duoTextMetrics(style: heading, scaler: scaler).baseline,
  );
}

/// How far the journal's heading sits below the status inset, on [grid].
double duoJournalTopInsetOf(BuildContext context, DuoReadingGrid grid) =>
    PaneLayoutScope.trackerOf(context, PaneAspect.mode).layout.mode == PaneMode.split
    ? duoHeadingTopOf(context, AppType.digits(DuoTheme.journalTitle), offset: grid.journalTop)
    : 0;

DuoReadingGrid duoReadingGridOf(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  final journal = duoTextMetrics(style: AppType.digits(DuoTheme.journalTitle), scaler: scaler);
  final meta = duoTextMetrics(style: AppType.digits(DuoTheme.metadata), scaler: scaler);
  final player = context.theme.player;
  return duoReadingGrid(
    journalLine: journal.height,
    metadataLine: meta.height,
    metadataBaseline: meta.baseline,
    playerHeight: duoPlayerHeight(
      waveHeight: player.waveHeight,
      controlSize: player.controlSize,
      rateLine: duoTextMetrics(
        style: AppType.digits(AppType.callout).copyWith(height: 1),
        scaler: scaler,
      ).height,
    ),
    dayHeight: duoDayHeight(
      letterLine:
          scaler.scale(AppType.caption.fontSize!) *
          AppType.lineHeightOf(AppType.caption, DefaultTextStyle.of(context).style),
      numberLine: scaler.scale(AppType.body.fontSize!) * AppType.body.height!,
    ),
  );
}

/// [duoFoldInsets] for the pane [context] sits in.
EdgeInsets duoFoldInsetsOf(BuildContext context) {
  final panes = PaneLayoutScope.maybeTrackerOf(context, PaneAspect.layout);
  return panes == null
      ? EdgeInsets.zero
      : duoFoldInsets(panes.layout, PaneScope.maybeOf(context)?.role);
}

/// [duoDetailInsets] for a scroll view under `SafeSides.scroll`, whose side
/// insets are [sides].
EdgeInsets duoDetailInsetsOf(
  BuildContext context, {
  required EdgeInsets sides,
  required double top,
  required double bottom,
}) => duoDetailInsets(
  width: MediaQuery.sizeOf(context).width + sides.horizontal,
  safe: MediaQuery.paddingOf(context) + sides,
  fold: duoFoldInsetsOf(context),
  top: top,
  bottom: bottom,
);

/// The settings kit's shapes and inks: the grouped look on the Duo's inner
/// display, the theme's own settings tokens everywhere else.
final class SettingsTokens {
  factory SettingsTokens.resolve(AppTheme theme, {required bool inner}) {
    final tokens = theme.settings;
    return SettingsTokens._(
      solidTiles: inner,
      cardRadius: inner ? DuoTheme.groupRadius : tokens.cardRadius,
      cardFill: inner ? theme.duo.surfaceGrouped : tokens.cardBackground,
      cardBorder: inner ? BorderSide.none : BorderSide(color: tokens.cardBorder),
      dividerStart: inner
          ? DuoTheme.groupInset + DuoTheme.groupIcon + AppSpacing.md
          : tokens.dividerInset,
      dividerEnd: inner ? DuoTheme.groupInset : 0,
      dividerHeight: inner ? AppDuo.separatorWidth : AppStroke.hairline,
      dividerColor: inner ? theme.duo.separator : tokens.dividerColor,
      tileSize: inner ? DuoTheme.groupIcon : tokens.iconTileSize,
      tileRadius: inner ? DuoTheme.groupIconRadius : tokens.iconTileRadius,
      tileFill: tokens.iconTileBackground,
      accentTileFill: inner ? theme.accent : tokens.iconTileBackground,
      tileGlyph: inner ? theme.onAccent : theme.text,
      tintedGlyph: inner ? theme.onDanger : null,
      textInset: inner ? 0 : AppSpacing.sm,
      infoPadding: inner
          ? const EdgeInsets.symmetric(vertical: AppSpacing.sm)
          : const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, AppSpacing.md),
      rowMinHeight: inner ? DuoTheme.groupRowHeight : 0,
      rowPadding: inner ? const EdgeInsets.all(DuoTheme.groupInset) : null,
    );
  }

  const SettingsTokens._({
    required this._solidTiles,
    required this.cardRadius,
    required this.cardFill,
    required this.cardBorder,
    required this.dividerStart,
    required this.dividerEnd,
    required this.dividerHeight,
    required this.dividerColor,
    required this.tileSize,
    required this.tileRadius,
    required this.tileFill,
    required this.accentTileFill,
    required this.tileGlyph,
    required this._tintedGlyph,
    required this.textInset,
    required this.infoPadding,
    required this.rowMinHeight,
    required this.rowPadding,
  });

  final bool _solidTiles;
  final double cardRadius;
  final Color cardFill;
  final BorderSide cardBorder;
  final double dividerStart;
  final double dividerEnd;
  final double dividerHeight;
  final Color dividerColor;
  final double tileSize;
  final double tileRadius;
  final Color tileFill;

  /// An accent tile's fill when it names no colour of its own.
  final Color accentTileFill;

  /// A glyph on an accent tile.
  final Color tileGlyph;
  final Color? _tintedGlyph;

  /// How far text beside a card (labels, notes, links) stands in from its edge.
  final double textInset;
  final EdgeInsets infoPadding;
  final double rowMinHeight;

  /// A row's own padding on the inner display; null keeps the row's.
  final EdgeInsets? rowPadding;

  /// The glyph on an action row's tile tinted [tint].
  Color actionGlyph(Color? tint) => tint == null ? tileGlyph : _tintedGlyph ?? tint;

  /// An action row's tile fill for [tint]; null keeps the accent tile's.
  Color? actionTile(Color? tint) => _solidTiles ? tint : tint?.withValues(alpha: AppAlpha.wash);
}

SettingsTokens settingsTokensOf(BuildContext context) =>
    SettingsTokens.resolve(context.theme, inner: duoInnerOf(context));

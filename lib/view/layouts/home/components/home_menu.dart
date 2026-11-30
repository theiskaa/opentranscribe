import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid/liquid.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:opentranscribe/core/app/deps.dart';
import 'package:opentranscribe/core/routes/home_destination.dart';
import 'package:opentranscribe/core/routes/routes.dart';
import 'package:opentranscribe/view/layouts/home/components/home_navigation_row.dart';
import 'package:opentranscribe/view/widgets/pane_frame.dart';
import 'package:opentranscribe/core/state/app_language_cubit.dart';
import 'package:opentranscribe/core/state/theme_cubit.dart';
import 'package:opentranscribe/core/utils/platform_caps.dart';
import 'package:opentranscribe/core/theming/app_icons.dart';
import 'package:opentranscribe/core/theming/app_dimens.dart';
import 'package:opentranscribe/core/theming/duo_theme.dart';
import 'package:opentranscribe/core/utils/url.dart';
import 'package:opentranscribe/l10n/generated/app_localizations.dart';
import 'package:opentranscribe/view/layouts/support/components/support_sheet.dart';
import 'package:opentranscribe/view/widgets/app_dropdown.dart';
import 'package:opentranscribe/view/widgets/app_menu.dart';
import 'package:opentranscribe/view/widgets/duo_style.dart';
import 'package:opentranscribe/view/widgets/locale_names.dart';

class HomeMenu extends StatefulWidget {
  const HomeMenu({this.color, this.sidebar = false, super.key});

  final Color? color;
  final bool sidebar;

  @override
  State<HomeMenu> createState() => _HomeMenuState();
}

class _HomeMenuState extends State<HomeMenu> {
  /// Read from the bundle so it is never out of step with the pubspec. Null
  /// until the async read lands; the row shows the bare label until then.
  String? _version;

  /// The GitHub mark's PNG bytes, loaded once. UIMenu has no SF Symbol for a
  /// brand logo, so the image travels to the native menu as bytes rather than
  /// by an asset-catalog name (which the plugin cannot reliably resolve). Null
  /// until the read lands; the Source row shows no mark until then.
  Uint8List? _githubBytes;

  /// The menu button, which the fallback language dropdown anchors to (the menu
  /// that offered the choice grew from the same spot).
  final GlobalKey _anchor = GlobalKey();

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = 'v${info.version} (${info.buildNumber})');
    });
    unawaited(_loadGithubMark());
  }

  /// Reads the GitHub mark once. Guarded: if the asset is unavailable (e.g. a
  /// hot restart before a full rebuild has bundled it), the Source row just
  /// shows no mark rather than throwing.
  Future<void> _loadGithubMark() async {
    try {
      final data = await rootBundle.load('assets/brand/github.png');
      if (mounted) setState(() => _githubBytes = data.buffer.asUint8List());
    } catch (_) {
      // No mark until the asset is bundled; nothing else to do.
    }
  }

  /// The app-language codes, one per supported UI locale.
  List<String> get _appCodes => [for (final l in AppLocalizations.supportedLocales) l.languageCode];

  void _pickAppLanguage(String current) async {
    final codes = _appCodes;
    final index = await _openDropdown(codes, current);
    if (index != null && mounted) {
      unawaited(context.read<AppLanguageCubit>().setLanguage(codes[index]));
    }
  }

  /// The fallback picker (non-native platforms): the app's anchored dropdown out
  /// of the menu button. On native glass the submenu carries the languages, and
  /// this is never called.
  Future<int?> _openDropdown(List<String> tags, String current) {
    return showAppDropdown(
      context,
      anchor: dropdownAnchorRect(_anchor, context),
      items: [
        for (final tag in tags)
          AppDropdownItem(
            label: localeDisplayName(tag),
            flag: localeFlag(tag),
            selected: tag == current,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final appLang = context.watch<AppLanguageCubit>().state;
    final sourceLabel = _version ?? l10n.menuSourceCode;

    final items = <AppMenuItem>[
      AppMenuItem(id: 'act:models', label: l10n.settingsModels, icon: AppIcons.waveform),
      AppMenuItem(id: 'act:reflections', label: l10n.reflectionsTitle, icon: AppIcons.calendar),
      AppMenuItem(id: 'act:notifications', label: l10n.settingsNotifications, icon: AppIcons.bell),
      AppMenuItem(id: 'act:cache', label: l10n.settingsCache, icon: AppIcons.internaldrive),
      AppMenuItem(id: 'act:backup', label: l10n.settingsBackup, icon: AppIcons.squareAndArrowUp),
      const AppMenuItem.divider(),
      AppMenuItem(id: 'act:appearance', label: l10n.settingsAppearance, icon: AppIcons.moonFill),
      AppMenuItem(
        id: 'act:applang',
        label: l10n.settingsAppLanguage,
        icon: AppIcons.textformat,
        children: [
          for (final locale in AppLocalizations.supportedLocales)
            AppMenuItem(
              id: 'app:${locale.languageCode}',
              label:
                  '${localeFlag(locale.toLanguageTag())}  '
                  '${localeDisplayName(locale.toLanguageTag())}',
              selected: locale.languageCode == appLang,
            ),
        ],
      ),
      const AppMenuItem.divider(),
      AppMenuItem(id: 'act:support', label: l10n.settingsSupport, icon: AppIcons.heart),
      AppMenuItem(id: 'act:source', label: sourceLabel, iconBytes: _githubBytes),
    ];

    if (widget.sidebar) {
      final selection = PaneSelectionScope.selectionOf(context);
      final selected = selection == null ? null : Uri(path: selection.path);
      return ListView(
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl, vertical: DuoTheme.pageTop),
        children: [
          HomeNavigationRow(
            label: l10n.homeNavigation,
            icon: AppIcons.houseFill,
            selected: HomeDestination.home.selectedBy(selected),
            onTap: () => Deps.i.router.selectHomeDetail(Routes.homeName),
          ),
          const SizedBox(height: AppSpacing.xxl),
          for (final item in items)
            if (item.isDivider)
              const SizedBox(height: AppSpacing.xxl)
            else
              _SidebarItem(
                key: ValueKey(item.id),
                rowKey: item.id == 'act:applang' ? _anchor : null,
                item: item,
                selected: HomeDestination.forAction(item.id!)?.selectedBy(selected) ?? false,
                onSelect: (id) => _select(id, appLang),
              ),
        ],
      );
    }

    final inner = duoInnerOf(context);
    return AppMenuButton(
      key: _anchor,
      icon: inner ? AppIcons.gearshape : AppIcons.ellipsis,
      semanticLabel: inner ? l10n.settingsButton : null,
      color: widget.color,
      items: items,
      onSelectedId: (id) => _select(id, appLang),
    );
  }

  void _select(String id, String appLang) {
    final destination = HomeDestination.forAction(id);
    if (destination != null) {
      if (widget.sidebar) {
        Deps.i.router.selectHomeDetail(destination.routeName);
      } else {
        context.pushNamed(destination.routeName);
      }
      return;
    }
    if (id.startsWith('app:')) {
      unawaited(context.read<AppLanguageCubit>().setLanguage(id.substring(4)));
      return;
    }
    switch (id) {
      case 'act:applang':
        _pickAppLanguage(appLang);
      case 'act:support':
        unawaited(showSupportSheet(context));
      case 'act:source':
        unawaited(openLink(kRepoUrl));
    }
  }
}

/// One settings destination in the Duo sidebar. The row that holds children
/// (the app language) opens them from a native popup over itself.
class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.item,
    required this.selected,
    required this.onSelect,
    this.rowKey,
    super.key,
  });

  final AppMenuItem item;
  final bool selected;
  final ValueChanged<String> onSelect;
  final Key? rowKey;

  @override
  Widget build(BuildContext context) {
    final row = HomeNavigationRow(
      key: rowKey,
      label: item.label,
      icon: item.icon,
      selected: selected,
      onTap: () => onSelect(item.id!),
    );
    if (item.children.isEmpty || !PlatformCaps.nativeGlass) return row;
    return Stack(
      children: [
        ExcludeSemantics(child: IgnorePointer(child: row)),
        Positioned.fill(
          child: LiquidPopupButton(
            bare: true,
            semanticLabel: item.label,
            isDark: context.theme.brightness == Brightness.dark,
            items: [
              for (final language in item.children)
                LiquidPopupButtonEntry(
                  value: language.id!,
                  label: language.label,
                  isSelected: language.selected,
                ),
            ],
            onSelected: onSelect,
          ),
        ),
      ],
    );
  }
}

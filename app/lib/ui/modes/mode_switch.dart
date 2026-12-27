// Launch-mode compatibility: 工作 is the only remaining mode.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../state/app_mode_state.dart';
import '../../state/ui_mode_state.dart';
import '../common/app_sheet.dart';
import '../common/sheet_title_bar.dart';
import '../settings/settings_widgets.dart';
import '../shell/page_frame.dart' show GlassIconButton;
import '../theme/app_icons.dart';
import '../theme/theme.dart';

Widget appModePage(AppMode mode) =>
    throw ArgumentError.value(mode, 'mode', '工作 is the home, not a page');

void openAppMode(BuildContext context, AppMode mode) {
  Navigator.of(context).popUntil((route) => route.isFirst);
  feelAppMode(mode);
}

void feelAppMode(AppMode mode) => Feel.moment(Haptic.modeWork, Cue.modeWork);

String appModeLabel(L10n l10n, AppMode mode) => l10n.modeWork;

IconData appModeIcon(AppMode mode) => AppIcons.chat;

Future<void> showModeSheet(BuildContext context, {AppMode current = AppMode.work}) => showAppSheet<void>(
  context,
  isScrollControlled: true,
  builder: (_) => ModeSheet(current: current, onOpen: (mode) => openAppMode(context, mode)),
);

/// The interface chooser; native and web remain the two available homes.
class ModeSheet extends ConsumerWidget {
  const ModeSheet({super.key, required this.current, required this.onOpen});

  final AppMode current;
  final ValueChanged<AppMode> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitleBar(l10n.modeSheetTitle),
          SheetGroup(
            margin: const EdgeInsets.fromLTRB(SheetTitleBar.inset, 0, SheetTitleBar.inset, 12),
            children: [
              SettingsTile(
                key: const ValueKey('mode-web'),
                icon: AppIcons.web,
                tinted: false,
                title: l10n.webSwitchToWeb,
                subtitle: l10n.hubInterfaceWebHint,
                onTap: () {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  unawaited(ref.read(uiModeProvider.notifier).set(UiMode.web));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ModeKey extends StatelessWidget {
  const ModeKey({super.key, this.current = AppMode.work, this.size = 36, this.tier = GlassTier.pill});

  final AppMode current;
  final double size;
  final GlassTier tier;

  @override
  Widget build(BuildContext context) => GlassIconButton(
    key: const ValueKey('mode-key'),
    icon: AppIcons.modes,
    tooltip: context.l10n.modeKeyTooltip,
    size: size,
    tier: tier,
    onPressed: () => unawaited(showModeSheet(context, current: current)),
  );
}

class ModeLaunch extends StatelessWidget {
  const ModeLaunch({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

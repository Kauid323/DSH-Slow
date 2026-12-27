// Voice output and calls remain available. Speech-to-text input and its model
// management have been removed from the app.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../speech/speech_audio.dart' show CallPause;
import '../../speech/speech_settings.dart';
import '../../speech/voice_output_settings.dart';
import '../../state/voice_settings.dart';
import '../speech/call/call_backdrop.dart';
import '../speech/speech_voice_page.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import 'settings_widgets.dart';

String voiceModeLabel(L10n l10n, VoiceMode mode) => switch (mode) {
  VoiceMode.auto => l10n.voiceModeAuto,
  VoiceMode.deepseek => l10n.voiceModeDeepseek,
  VoiceMode.system => l10n.voiceModeSystem,
  VoiceMode.engine => l10n.voiceModeEngine,
  VoiceMode.cloud => l10n.voiceModeCloud,
};

/// The 朗读 voice in a few words, for its row.
String speechVoiceLabel(L10n l10n, CompanionVoiceSettings? voice) => switch (voice) {
  null => '',
  CompanionVoiceSettings(source: CompanionVoiceSource.deepseek, deepseekVoice: 'tide') =>
    '${l10n.speechVoiceDeepseek} · ${l10n.speechVoiceTideShort}',
  CompanionVoiceSettings(source: CompanionVoiceSource.deepseek) =>
    '${l10n.speechVoiceDeepseek} · ${l10n.speechVoiceStellaShort}',
  CompanionVoiceSettings(source: CompanionVoiceSource.system) => l10n.companionVoiceSystem,
  CompanionVoiceSettings(source: CompanionVoiceSource.preset) => voice.presetInfo.name,
  CompanionVoiceSettings(source: CompanionVoiceSource.openai) => l10n.companionVoiceOpenai,
  CompanionVoiceSettings(source: CompanionVoiceSource.custom) => l10n.companionVoiceCustom,
};

class VoiceSettingsTile extends ConsumerWidget {
  const VoiceSettingsTile({super.key, this.tint = 0});
  final int tint;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsTile(
    key: const ValueKey('settings-voice'),
    icon: AppIcons.readAloud,
    tint: tint,
    spot: SettingsIndex.entry(SettingsPageId.voice),
    value: Text(speechVoiceLabel(context.l10n, ref.watch(speechVoiceSettingsProvider))),
    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VoiceSettingsPage())),
  );
}

class VoiceSettingsPage extends ConsumerWidget {
  const VoiceSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final call = ref.watch(callSettingsProvider);
    final calls = ref.read(callSettingsProvider.notifier);
    return AppPage.list(
      title: l10n.voiceSettingsTitle,
      children: [
        SettingsSection(
          title: l10n.speechReadSection,
          footer: Text(l10n.speechReadFooter),
          children: [
            SettingsTile(
              key: const ValueKey('speech-voice'),
              icon: AppIcons.readAloud,
              tinted: false,
              spot: SettingsIndex.entry(SettingsPageId.voiceReading),
              value: Text(speechVoiceLabel(l10n, ref.watch(speechVoiceSettingsProvider))),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SpeechVoicePage(shared: true)),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.speechCallSection,
          footer: Text(l10n.speechCallFooter),
          children: [
            SettingsTile(
              key: const ValueKey('speech-call-backdrop'),
              title: l10n.speechBackdropTitle,
              value: Text(switch (call.backdrop) {
                CallBackdrop.sea => l10n.speechBackdropSea,
                CallBackdrop.image => l10n.speechBackdropImage,
              }),
              onTap: () => unawaited(showCallBackdropSheet(context)),
            ),
            SettingsSwitchTile(
              key: const ValueKey('speech-call-barge-in'),
              title: l10n.speechCallBargeIn,
              subtitle: l10n.speechCallBargeInHint,
              value: call.bargeIn,
              onChanged: (on) => unawaited(calls.edit((saved) => saved.copyWith(bargeIn: on))),
            ),
            SettingsSegmentTile<CallPause>(
              key: const ValueKey('speech-call-pause'),
              title: l10n.speechCallPause,
              subtitle: l10n.speechCallPauseHint,
              segments: callPauseSegments(l10n),
              selected: call.pause,
              onChanged: (pause) => unawaited(calls.edit((saved) => saved.copyWith(pause: pause))),
            ),
            SettingsSwitchTile(
              key: const ValueKey('speech-call-spoken'),
              title: l10n.speechCallSpoken,
              subtitle: l10n.speechCallSpokenHint,
              value: call.spoken,
              onChanged: (on) => unawaited(calls.edit((saved) => saved.copyWith(spoken: on))),
            ),
            SettingsSwitchTile(
              key: const ValueKey('speech-call-speaker'),
              title: l10n.speechCallSpeaker,
              subtitle: l10n.speechCallSpeakerHint,
              value: call.speaker,
              onChanged: (on) => unawaited(calls.edit((saved) => saved.copyWith(speaker: on))),
            ),
            SettingsSwitchTile(
              key: const ValueKey('speech-call-cue'),
              title: l10n.speechCallCue,
              subtitle: l10n.speechCallCueHint,
              value: call.cue,
              onChanged: (on) => unawaited(calls.edit((saved) => saved.copyWith(cue: on))),
            ),
            SettingsSwitchTile(
              key: const ValueKey('speech-call-background'),
              title: l10n.speechCallBackground,
              subtitle: l10n.speechCallBackgroundHint,
              value: call.background,
              onChanged: (on) => unawaited(calls.edit((saved) => saved.copyWith(background: on))),
            ),
          ],
        ),
      ],
    );
  }
}

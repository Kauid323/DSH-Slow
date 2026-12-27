// The app now has one launch mode: work. Keep the type for callers that
// describe the launch entry, without persisting removed modes.
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppMode { work }

class AppModeState {
  const AppModeState({this.startup = AppMode.work, this.loaded = true});

  final AppMode startup;
  final bool loaded;
}

class AppModeController extends Notifier<AppModeState> {
  @override
  AppModeState build() => const AppModeState();

  Future<void> setStartup(AppMode mode) async {
    state = const AppModeState();
  }
}

final appModeProvider = NotifierProvider<AppModeController, AppModeState>(AppModeController.new);

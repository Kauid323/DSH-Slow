// Anonymous usage collection and upload were removed. Keep a no-op provider for
// callers that still report local feature counters.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'usage_v4_ledger.dart' show UsageOperation, UsageOutcome;

export 'usage_ledger.dart' show UsageCount;
export 'usage_v4_ledger.dart' show UsageTokenSource, UsageOperation, UsageOutcome;

class UsageStatsState {
  const UsageStatsState({this.loaded = true, this.enabled = false, this.noticed = true, this.v4Noticed = true});
  final bool loaded;
  final bool enabled;
  final bool noticed;
  final bool v4Noticed;
  bool get collecting => false;
  UsageStatsState copyWith({bool? loaded, bool? enabled, bool? noticed, bool? v4Noticed}) => this;
}

typedef UsageSettlement = void Function(UsageOutcome, {UsageOperation? actual});

class UsageStatsController extends Notifier<UsageStatsState> {
  static const enabledKey = 'usage_stats_enabled';
  static const noticedKey = 'usage_stats_noticed';
  @override
  UsageStatsState build() => const UsageStatsState();
  Future<void> setEnabled(bool _) async {}
  void markNoticed() {}
  void count(Object _) {}
  void plugins(int _) {}
  bool get observesChatLogUsage => false;
  void chatLogUsage(Object? _, {required bool partial, required bool local}) {}
  void tokens(int input, int output) {}
  UsageSettlement? beginOperation(Object _) => null;
}

final usageStatsProvider = NotifierProvider<UsageStatsController, UsageStatsState>(UsageStatsController.new);

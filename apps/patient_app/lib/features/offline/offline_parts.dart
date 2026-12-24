import 'package:asani_core/asani_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/offline_store.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';

/// The saved tokens of the person who is offline.
final savedTokensProvider = FutureProvider.autoDispose<SavedTokens?>((ref) async {
  final uid = ref.watch(authStateProvider.select((a) => a.value?.offlineUid));
  return uid == null ? null : ref.watch(offlineStoreProvider).load(uid);
});

/// "Today, 4:32 PM" / "Yesterday, 4:32 PM" / "Sun, 29 Nov, 4:32 PM"
String updatedLabel(DateTime at, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final days = today.difference(dateOnly(at)).inDays;
  final day = days == 0 ? 'Today' : (days == 1 ? 'Yesterday' : Fmt.shortDay(dayKey(at)));
  return '$day, ${Fmt.clock(at)}';
}

/// False while the offline page may still show its "You're back online" ending; the router waits for it before it opens
/// Home (D-109).
class OfflineEnding extends Notifier<bool> {
  @override
  bool build() {
    // Every new time offline has its own ending.
    ref.listen(authStateProvider, (_, next) {
      if (next.value?.status == AuthStatus.offline) state = false;
    });
    return false;
  }

  void finish() => state = true;
}

final offlineEndingProvider = NotifierProvider<OfflineEnding, bool>(OfflineEnding.new);

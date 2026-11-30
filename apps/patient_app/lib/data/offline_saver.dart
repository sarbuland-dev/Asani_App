import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/token/slip_card.dart';
import 'offline_store.dart';
import 'providers.dart';
import 'repositories/repositories.dart';

/// When the token list last arrived. The 30-second clock must not move this on.
final _tokensReadAtProvider = Provider<DateTime>((ref) {
  ref.watch(myTokensProvider);
  return DateTime.now();
});

typedef _Snapshot = ({String uid, DateTime readAt, List<SlipData> slips});

/// What should be on the phone now. Null while anything is still loading or has
/// failed, so a bad connection never replaces a good copy.
final _snapshotProvider = Provider<_Snapshot?>((ref) {
  final auth = ref.watch(authStateProvider).value;
  final uid = auth?.user?.uid;
  if (auth?.status != AuthStatus.signedIn || uid == null) return null;
  final all = ref.watch(myTokensProvider);
  final active = ref.watch(myActiveTokensProvider);
  if (all.isLoading || all.hasError || !active.hasValue) return null;
  final slips = <SlipData>[];
  for (final token in active.value!.where((t) => t.status.isActive)) {
    final doctor = ref.watch(doctorProvider(token.doctorId)).value;
    final clinic = ref.watch(clinicProvider(token.clinicId)).value;
    if (doctor == null || clinic == null) return null;
    slips.add(SlipData.of(token, doctor, clinic));
  }
  return (uid: uid, readAt: ref.watch(_tokensReadAtProvider), slips: slips);
});

/// Keeps the saved copy up to date, and removes it on log out or account
/// deletion (D-74). The app watches this once.
final offlineSaverProvider = Provider<void>((ref) {
  final store = ref.watch(offlineStoreProvider);
  ref.listen(authStateProvider, (previous, next) {
    final before = previous?.value?.status;
    final now = next.value?.status;
    final leftAccount = now == AuthStatus.signedOut && (before == AuthStatus.signedIn || before == AuthStatus.offline);
    // needsProfile: this login has no account any more (or not yet).
    if (leftAccount || now == AuthStatus.needsProfile) store.clear();
  });
  ref.listen(_snapshotProvider, (_, s) {
    if (s != null) store.save(SavedTokens(uid: s.uid, updatedAt: s.readAt, slips: s.slips));
  }, fireImmediately: true);
});

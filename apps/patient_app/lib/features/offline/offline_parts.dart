import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/offline_store.dart';
import '../../data/providers.dart';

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

/// Board P16's wifi-with-a-line.
const offlineIcon = Icons.wifi_off_rounded;

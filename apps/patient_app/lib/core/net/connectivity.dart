import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:asani_ui/asani_ui.dart';
import 'package:asani_core/asani_core.dart';

import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';

/// Online or not (ARCHITECTURE.md §8). Only today's and upcoming token slips are
/// kept on the phone (D-74); booking and cancelling need a connection. If the check itself
/// fails (e.g. in tests), we assume online rather than block the user.
final onlineProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  bool online(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
  try {
    yield online(await c.checkConnectivity());
    yield* c.onConnectivityChanged.map(online);
  } catch (_) {
    yield true;
  }
});

/// True unless we know we're offline.
final isOnlineProvider = Provider<bool>((ref) => ref.watch(onlineProvider).value ?? true);

/// D-98: live data comes back by itself. Counts up when the internet returns, when the network changes
/// (Wi-Fi <-> mobile data) or when the app comes back after 30 s or more in the background. Live data
/// listens to it and opens its Realtime feeds again, so nobody has to refresh a page by hand.
class Reconnect extends Notifier<int> {
  List<ConnectivityResult>? _last;
  DateTime? _hiddenAt;

  @override
  int build() {
    StreamSubscription<List<ConnectivityResult>>? sub;
    var disposed = false;
    // Ask once first: where there is no connectivity plugin (tests) this fails and nothing listens.
    final c = Connectivity();
    c.checkConnectivity().then((first) {
      if (disposed) return;
      _last = first;
      sub = c.onConnectivityChanged.listen((now) {
        final before = _last;
        _last = now;
        final online = now.any((x) => x != ConnectivityResult.none);
        if (before != null && online && !_same(before, now)) state++;
      }, onError: (Object _) {});
    }, onError: (Object _) {});
    // Only inside a running app (plain unit tests have no Flutter binding).
    AppLifecycleListener? life;
    try {
      life = AppLifecycleListener(
        onHide: () => _hiddenAt ??= DateTime.now(),
        onShow: () {
          final at = _hiddenAt;
          _hiddenAt = null;
          if (at != null && DateTime.now().difference(at) >= const Duration(seconds: 30)) state++;
        },
      );
    } catch (_) {}
    ref.onDispose(() {
      disposed = true;
      sub?.cancel();
      life?.dispose();
    });
    return 0;
  }

  static bool _same(List<ConnectivityResult> a, List<ConnectivityResult> b) => a.toSet().containsAll(b) && b.toSet().containsAll(a);

  /// For tests and a manual "reload".
  void now() => state++;
}

final reconnectProvider = NotifierProvider<Reconnect, int>(Reconnect.new);

/// When the app went offline, for "Offline, last updated 4:32 PM".
class OfflineSince extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    ref.listen(isOnlineProvider, (_, online) => state = online ? null : (state ?? DateTime.now()));
    return ref.read(isOnlineProvider) ? null : DateTime.now();
  }
}

final offlineSinceProvider = NotifierProvider<OfflineSince, DateTime?>(OfflineSince.new);

/// DESIGN.md §6 / PRD §6: top banner while offline; cached data stays visible.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final since = ref.watch(offlineSinceProvider);
    // The "Saved tokens" screens say they are offline themselves (D-74).
    final savedScreens = ref.watch(authStateProvider).value?.status == AuthStatus.offline;
    if (since == null || savedScreens) return child;
    return Column(children: [
      Material(
        color: AppColors.textPrimary,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
            child: Row(children: [
              const Icon(Icons.cloud_off_rounded, size: 18, color: AppColors.onPrimary),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(
                  'Offline, last updated ${Fmt.clock(since)}',
                  style: AppText.labelMedium.copyWith(color: AppColors.onPrimary),
                ),
              ),
            ]),
          ),
        ),
      ),
      // The banner already covers the status bar.
      Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
    ]);
  }
}

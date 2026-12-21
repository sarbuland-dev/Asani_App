import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../admin/notifications_screen.dart';

/// Sidebar icon: a bell that rings once and a cream count badge that pops when a new notification arrives (D-93).
/// No badge at 0, "9+" above 9. With reduced motion nothing moves.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key, required this.count, required this.color});
  final int count;
  final Color color;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didUpdateWidget(NotificationBell old) {
    super.didUpdateWidget(old);
    if (widget.count > old.count && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = _c.value;
          final angle = math.sin(t * math.pi * 6) * 0.35 * (1 - t);
          return Transform.rotate(angle: angle, alignment: Alignment.topCenter, child: Icon(Icons.notifications_none_rounded, size: 18, color: widget.color));
        },
      );
}

/// The count badge of the Notifications sidebar item.
class NotificationBadge extends StatelessWidget {
  const NotificationBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return TweenAnimationBuilder<double>(
      key: ValueKey(count),
      tween: Tween(begin: reduce ? 1 : 0.6, end: 1),
      duration: const Duration(milliseconds: 350),
      curve: Curves.elasticOut,
      builder: (_, v, child) => Transform.scale(scale: v, child: child),
      child: Semantics(
        label: '$count unread',
        child: Container(
          constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(999)),
          child: Text(count > 9 ? '9+' : '$count', style: AppText.labelSmall.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primary)),
        ),
      ),
    );
  }
}

/// Shows a card at the top right when a new notification arrives while the Super Admin is in the panel.
/// Newest on top, at most 3. It stays 6 seconds (a thin line runs down), hovering pauses it, X closes it,
/// "View" or a click opens the clinic.
class NotificationToastHost extends ConsumerStatefulWidget {
  const NotificationToastHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<NotificationToastHost> createState() => _NotificationToastHostState();
}

class _NotificationToastHostState extends ConsumerState<NotificationToastHost> {
  /// Ids already seen; null until the first list has arrived (those are not "new").
  Set<String>? _seen;
  final List<AdminNotification> _toasts = [];

  void _onList(List<AdminNotification> list) {
    final loading = ref.read(adminDataLoadingProvider);
    if (loading) return;
    final seen = _seen;
    if (seen == null) {
      _seen = {for (final n in list) n.id};
      return;
    }
    final fresh = [for (final n in list) if (!seen.contains(n.id)) n];
    if (fresh.isEmpty) return;
    seen.addAll(fresh.map((n) => n.id));
    final show = fresh.where((n) => n.unread).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (show.isEmpty) return;
    setState(() {
      for (final n in show) {
        _toasts.insert(0, n);
      }
      while (_toasts.length > 3) {
        _toasts.removeLast();
      }
    });
  }

  void _close(String id) => setState(() => _toasts.removeWhere((n) => n.id == id));

  @override
  Widget build(BuildContext context) {
    ref.listen<List<AdminNotification>>(notificationsProvider, (_, next) => _onList(next));
    ref.listen<bool>(adminDataLoadingProvider, (_, loading) {
      if (!loading) _onList(ref.read(notificationsProvider));
    });
    if (_seen == null && !ref.read(adminDataLoadingProvider)) {
      _seen = {for (final n in ref.read(notificationsProvider)) n.id};
    }
    return Stack(children: [
      Positioned.fill(child: widget.child),
      if (_toasts.isNotEmpty)
        Positioned(
          top: 16,
          right: 20,
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final n in _toasts)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Toast(
                  key: ValueKey(n.id),
                  n: n,
                  onClose: () => _close(n.id),
                  onOpen: () {
                    _close(n.id);
                    context.go(notificationPath(n));
                  },
                ),
              ),
          ]),
        ),
    ]);
  }
}

class _Toast extends StatefulWidget {
  const _Toast({super.key, required this.n, required this.onClose, required this.onOpen});
  final AdminNotification n;
  final VoidCallback onClose;
  final VoidCallback onOpen;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onClose();
    })
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final s = NotificationStyle.of(n.kind);
    return MouseRegion(
      onEnter: (_) => _c.stop(),
      onExit: (_) => _c.forward(),
      child: Material(
        color: LightColors.surface,
        elevation: 8,
        shadowColor: AppColors.primary.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          liveRegion: true,
          child: InkWell(
            onTap: widget.onOpen,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 4, 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 36, height: 36, decoration: BoxDecoration(color: s.bg, shape: BoxShape.circle), child: Icon(s.icon, size: 18, color: s.fg)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.kind.label.toUpperCase(), style: ClinicText.caps.copyWith(fontSize: 10.5, color: s.fg)),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: n.clinicName, style: const TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(text: ' ${n.body}'),
                        ]),
                        style: AppText.bodyMedium.copyWith(fontSize: 13.5, height: 1.35, color: LightColors.textPrimary),
                      ),
                      TextButton(
                        onPressed: widget.onOpen,
                        style: TextButton.styleFrom(minimumSize: const Size(40, 40), padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                        child: const Text('View'),
                      ),
                    ]),
                  ),
                  IconButton(tooltip: 'Close', onPressed: widget.onClose, icon: const Icon(Icons.close_rounded, size: 18)),
                ]),
              ),
              AnimatedBuilder(
                animation: _c,
                builder: (_, _) => LinearProgressIndicator(value: 1 - _c.value, minHeight: 3, color: AppColors.primary, backgroundColor: AppColors.cream),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

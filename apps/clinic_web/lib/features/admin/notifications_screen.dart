import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/clinic_kit.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_kit.dart';

/// Icon and colours of a notification (board A22): amber PIN reset, red payment, blue pilot, grey status.
class NotificationStyle {
  const NotificationStyle(this.icon, this.fg, this.bg);
  final IconData icon;
  final Color fg;
  final Color bg;

  static NotificationStyle of(NotificationKind k) => switch (k) {
        NotificationKind.pinReset => const NotificationStyle(Icons.lock_outline_rounded, LightColors.warningText, LightColors.warningContainer),
        NotificationKind.paymentOverdue => const NotificationStyle(Icons.credit_card_rounded, LightColors.dangerText, LightColors.dangerContainer),
        NotificationKind.pilotEnding => const NotificationStyle(Icons.event_outlined, AppColors.infoDark, LightColors.infoContainer),
        NotificationKind.clinicStatus => const NotificationStyle(Icons.pause_rounded, LightColors.textSecondary, AppColors.cream),
      };
}

/// Where a notification leads: the clinic page, scrolled to the matching card (D-93).
String notificationPath(AdminNotification n) => '/admin/clinics/${n.clinicId}?focus=${n.kind.focus}';

/// "Today", "Yesterday" or "Earlier", by Pakistan date.
String _group(DateTime at, DateTime now) {
  final d = DateUtils.dateOnly(at), t = DateUtils.dateOnly(now);
  final diff = t.difference(d).inDays;
  return diff <= 0 ? 'TODAY' : (diff == 1 ? 'YESTERDAY' : 'EARLIER');
}

String _time(DateTime at, DateTime now) {
  final diff = now.difference(at);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (_group(at, now) == 'TODAY') return Fmt.clock(at);
  if (_group(at, now) == 'YESTERDAY') return Fmt.clock(at);
  return WebFmt.date(at);
}

/// Board A22: the Super Admin's notifications. A notification is marked read when the clinic is opened.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  /// null = All, [_unreadOnly] = the Unread chip.
  NotificationKind? _kind;
  bool _unreadOnly = false;

  void _pick(NotificationKind? kind, bool unreadOnly) => setState(() {
        _kind = kind;
        _unreadOnly = unreadOnly;
      });

  @override
  Widget build(BuildContext context) {
    if (ref.watch(adminDataLoadingProvider)) return const AdminLoading(title: 'Notifications');
    final all = ref.watch(notificationsProvider);
    final unread = all.where((n) => n.unread).length;
    final now = pktNow();
    final shown = [
      for (final n in all)
        if ((_kind == null || n.kind == _kind) && (!_unreadOnly || n.unread)) n,
    ];
    int unreadOf(NotificationKind k) => all.where((n) => n.kind == k && n.unread).length;

    Widget chip(String label, {required bool on, required VoidCallback onTap, int? count, IconData? icon, Color? iconColor}) => Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: on ? AppColors.primary : LightColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? AppColors.primary : LightColors.border, width: 1.5),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 14, color: on ? AppColors.onPrimary : iconColor), const SizedBox(width: 6)],
                Text(label, style: AppText.labelMedium.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: on ? AppColors.onPrimary : LightColors.textPrimary)),
                if (count != null && count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(999)),
                    child: Text('$count', style: AppText.labelSmall.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: on ? AppColors.primary : LightColors.textSecondary)),
                  ),
                ],
              ]),
            ),
          ),
        );

    final groups = <String, List<AdminNotification>>{};
    for (final n in shown) {
      groups.putIfAbsent(_group(n.createdAt, now), () => []).add(n);
    }

    return AdminPage(
      title: 'Notifications',
      subtitle: unread == 0 ? 'All read' : '$unread unread',
      search: false,
      actions: [
        TextButton.icon(
          onPressed: unread == 0 ? null : () => runAction(context, () => ref.read(repositoryProvider).markAllNotificationsRead(), success: 'All notifications marked as read.'),
          icon: const Icon(Icons.done_all_rounded, size: 18),
          label: const Text('Mark all as read'),
        ),
      ],
      children: [
        Row(children: [
          const Icon(Icons.visibility_outlined, size: 16, color: LightColors.textSecondary),
          const SizedBox(width: 8),
          Text('A notification is marked read when you open the clinic.', style: ClinicText.small.copyWith(fontSize: 13)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          chip('All', on: _kind == null && !_unreadOnly, onTap: () => _pick(null, false)),
          chip('Unread', on: _unreadOnly, count: unread, onTap: () => _pick(null, true)),
          for (final k in NotificationKind.values)
            chip(k.label,
                on: _kind == k,
                count: unreadOf(k),
                icon: NotificationStyle.of(k).icon,
                iconColor: NotificationStyle.of(k).fg,
                onTap: () => _pick(k, false)),
        ]),
        const SizedBox(height: 16),
        if (all.isEmpty)
          const EmptyState(icon: Icons.task_alt_rounded, title: 'You are all caught up.', message: 'New requests from clinics will appear here.')
        else if (shown.isEmpty)
          const EmptyState(icon: Icons.filter_list_off_rounded, title: 'Nothing here', message: 'No notifications match this filter.')
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final g in const ['TODAY', 'YESTERDAY', 'EARLIER'])
                if (groups[g] case final list?) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
                    child: Text(g, style: ClinicText.caps.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ),
                  for (final n in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: NotificationRow(n, now: now)),
                ],
            ]),
          ),
      ],
    );
  }
}

/// One notification card (board A22): icon, clinic name and sentence, time, unread dot, chevron.
class NotificationRow extends StatefulWidget {
  const NotificationRow(this.n, {super.key, required this.now});
  final AdminNotification n;
  final DateTime now;

  @override
  State<NotificationRow> createState() => _NotificationRowState();
}

class _NotificationRowState extends State<NotificationRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final s = NotificationStyle.of(n.kind);
    final waitingPin = n.kind == NotificationKind.pinReset && n.resolvedAt == null;
    final donePin = n.kind == NotificationKind.pinReset && n.resolvedAt != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: n.unread ? ClinicColors.tint.withValues(alpha: 0.65) : LightColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: n.unread ? AppColors.primarySoft.withValues(alpha: 0.45) : LightColors.border),
          boxShadow: _hover ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 26, offset: const Offset(0, 12))] : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.go(notificationPath(n)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: s.bg, shape: BoxShape.circle),
                  child: Icon(s.icon, size: 19, color: s.fg),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: n.clinicName, style: const TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: ' ${n.body}'),
                      ]),
                      style: AppText.bodyMedium.copyWith(fontSize: 14, height: 1.4, color: LightColors.textPrimary),
                    ),
                    if (waitingPin)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: LightColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFCD9B6), width: 1.5),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.lock_outline_rounded, size: 13, color: LightColors.warningText),
                            const SizedBox(width: 6),
                            Text('Open clinic and reset PIN', style: AppText.labelSmall.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: LightColors.warningText)),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right_rounded, size: 14, color: LightColors.warningText),
                          ]),
                        ),
                      ),
                    if (donePin)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: CChip.green('PIN reset done · ${Fmt.clock(n.resolvedAt!)}', dot: false, icon: Icons.check_rounded),
                      ),
                  ]),
                ),
                const SizedBox(width: 10),
                Text(_time(n.createdAt, widget.now), style: ClinicText.small),
                const SizedBox(width: 12),
                n.unread
                    ? Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle))
                    : const SizedBox(width: 9),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  transform: Matrix4.translationValues(_hover ? 4 : 0, 0, 0),
                  width: 40,
                  height: 40,
                  child: Icon(Icons.chevron_right_rounded, size: 22, color: _hover ? AppColors.primary : LightColors.textMuted),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

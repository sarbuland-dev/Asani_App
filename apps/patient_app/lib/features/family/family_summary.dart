import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'family_pulse.dart';

typedef MemberVisits = ({String name, int visits});

/// Family summary (board P13, D-99): the family's completed visits as a
/// heart-monitor line, one beat per member (most visits first, a taller beat for
/// more visits), then the live tokens and pending follow-ups. The card is always
/// shown (D-69): with no visits the line loops into a beating heart over a short
/// tips card. A button that would show zero is hidden.
class FamilySummaryCard extends StatefulWidget {
  const FamilySummaryCard({
    super.key,
    required this.members,
    required this.liveTokens,
    required this.followUps,
    required this.onLiveTokens,
    required this.onFollowUps,
  });

  final List<MemberVisits> members;
  final int liveTokens;
  final int followUps;
  final VoidCallback onLiveTokens;
  final VoidCallback? onFollowUps;

  @override
  State<FamilySummaryCard> createState() => _FamilySummaryCardState();
}

class _FamilySummaryCardState extends State<FamilySummaryCard> with SingleTickerProviderStateMixin, ReplayOnShow {
  /// A time well past every draw-in and pop-up.
  static const _settled = 100.0;

  /// Seconds since the card appeared; everything that moves is read from it.
  final _time = ValueNotifier<double>(_settled);
  late final Ticker _ticker;
  final double _from = 0;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) => _time.value = _from + elapsed.inMicroseconds / 1e6);
  }

  @override
  void onHidden() {
    if (_still) return;
    _ticker.stop();
    _time.value = 0;
  }

  /// D-102: the line draws in again every time the tab is shown.
  @override
  void onShown() {
    if (_still) return;
    _ticker.stop();
    _time.value = 0;
    _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _ticker.stop();
      _time.value = _settled;
    } else if (!_ticker.isActive) {
      _time.value = _from;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.members;
    final total = members.fold(0, (sum, m) => sum + m.visits);
    // Most visits first; members with the same number keep their usual order.
    final order = List.generate(members.length, (i) => i)
      ..sort((a, b) {
        final byVisits = members[b].visits.compareTo(members[a].visits);
        return byVisits != 0 ? byVisits : a.compareTo(b);
      });
    final sorted = [for (final i in order) members[i]];
    final live = widget.liveTokens;
    final followUps = widget.followUps;
    final chips = [
      if (live > 0)
        _SummaryChip(
          icon: Icons.confirmation_number_outlined,
          label: '$live live ${live == 1 ? 'token' : 'tokens'}',
          color: AppColors.primaryContainer,
          onColor: AppColors.primary,
          onTap: widget.onLiveTokens,
        ),
      if (followUps > 0)
        _SummaryChip(
          icon: Icons.event_outlined,
          label: '$followUps ${followUps == 1 ? 'follow-up' : 'follow-ups'}',
          // Lime marks follow-ups, as on Home.
          color: AppColors.lime.withValues(alpha: 0.18),
          onColor: AppColors.onLimeMuted,
          onTap: widget.onFollowUps,
        ),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(Gap.lg, 14, Gap.lg, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.12), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(total == 0 ? 'Family pulse' : '$total ${total == 1 ? 'visit' : 'visits'} so far',
                style: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          PulseChip(label: total == 0 ? 'Ready' : 'Family pulse', time: _time),
        ]),
        const SizedBox(height: 6),
        if (total == 0) NoVisitsPulse(members: sorted, time: _time, still: _still) else PulseChart(members: sorted, time: _time, still: _still),
        if (chips.isNotEmpty) const SizedBox(height: Gap.sm),
        if (chips.isNotEmpty)
          Row(children: [
            for (var i = 0; i < chips.length; i++) ...[
              if (i > 0) const SizedBox(width: Gap.sm),
              Expanded(child: chips[i]),
            ],
          ]),
      ]),
    );
  }
}

/// The colour of the member at [index] (most visits first).
Color memberColor(int index) =>
    const [AppColors.primary, AppColors.lime, AppColors.primaryLight, AppColors.primarySoft][index % 4];

/// A small round avatar with the member's initials.
class MemberDot extends StatelessWidget {
  const MemberDot({super.key, required this.name, required this.color});
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.surface, width: 2),
          boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.16), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Text(Fmt.initials(name),
            textScaler: TextScaler.noScaling,
            style: AppText.labelSmall.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color.computeLuminance() > 0.25 ? AppColors.navy : AppColors.onPrimary)),
      );
}

/// Grows from 0 to 1 and back to rest once every [period] seconds, like "lub-dub".
double lubDub(double time, double period, double size) {
  final t = (time % period) / period;
  double bump(double from, double to) => t > from && t < to ? math.sin((t - from) / (to - from) * math.pi) : 0;
  return 1 + size * bump(0, 0.22) + size * 0.5 * bump(0.22, 0.4);
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.icon, required this.label, required this.color, required this.onColor, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final Color onColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: Gap.xs),
              child: Row(children: [
                Icon(icon, size: 16, color: onColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(label,
                      style: AppText.labelSmall.copyWith(color: onColor, fontWeight: FontWeight.w700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

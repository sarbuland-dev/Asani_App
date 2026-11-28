import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';

/// S-12 Active (board P14, D-70): the token closest to its turn as a big card
/// with a queue ring; the other active tokens as slim rows under it.
class ActiveTokensView extends ConsumerWidget {
  const ActiveTokensView({super.key, required this.tokens});

  /// The active tokens in date and number order.
  final List<Token> tokens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dayKey(nowFrom(ref));
    // Closest to its turn first: "Your turn", then today's running queues by
    // how many are ahead; everything else keeps its date order.
    int rank(Token t) {
      if (t.status == TokenStatus.called) return 0;
      if (t.date != today || !(t.status == TokenStatus.booked || t.status == TokenStatus.arrived)) return 1000000;
      final pos = ref.watch(tokenPositionProvider(t.id)).value;
      return pos?.day.sessionStatus == SessionStatus.running ? 1 + pos!.ahead : 1000000;
    }

    final ranks = {for (final t in tokens) t.id: rank(t)};
    final order = List.generate(tokens.length, (i) => i)
      ..sort((a, b) {
        final by = ranks[tokens[a].id]!.compareTo(ranks[tokens[b].id]!);
        return by != 0 ? by : a.compareTo(b);
      });
    final first = tokens[order.first];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      QueueRingCard(key: ValueKey('ring-${first.id}'), token: first),
      for (final i in order.skip(1)) _MiniTokenRow(token: tokens[i]),
    ]);
  }
}

/// What the ring and its labels say for one token right now.
class _RingFacts {
  _RingFacts(WidgetRef ref, this.token) {
    now = nowFrom(ref);
    isToday = token.date == dayKey(now);
    pos = isToday ? ref.watch(tokenPositionProvider(token.id)).value : null;
    session = pos?.day.sessionStatus;
    called = token.status == TokenStatus.called;
    final waiting = token.status == TokenStatus.booked || token.status == TokenStatus.arrived;
    // The ring fills only while today's queue has started and this token is in it.
    inQueue = waiting && pos != null && (session == SessionStatus.running || session == SessionStatus.paused);
  }

  final Token token;
  late final DateTime now;
  late final bool isToday;
  late final TokenPosition? pos;
  late final SessionStatus? session;
  late final bool called;
  late final bool inQueue;

  int get ahead => pos?.ahead ?? 0;

  /// Served so far ÷ tokens up to this one.
  double get fill {
    if (called) return 1;
    if (!inQueue || token.number <= 0) return 0;
    return ((token.number - 1 - ahead) / token.number).clamp(0.0, 1.0);
  }

  /// The chip at the top left of the big card and on a slim row.
  (String, Color, Color) get chip {
    if (called) return ('Your turn', AppColors.info, AppColors.surface);
    return switch (token.status) {
      TokenStatus.skipped => ('Turn passed', AppColors.warningContainer, AppColors.warningText),
      TokenStatus.onHold => ('On hold', AppColors.warningContainer, AppColors.warningText),
      _ when inQueue && session == SessionStatus.running => ('Live now', AppColors.primary, AppColors.onPrimary),
      _ when inQueue => ('Paused', AppColors.warningContainer, AppColors.warningText),
      _ => ('Booked', AppColors.cream, AppColors.textSecondary),
    };
  }

  /// The line under the token number.
  String get line {
    if (called) return 'Go in now';
    if (token.status == TokenStatus.skipped) return 'Go to reception';
    if (token.status == TokenStatus.onHold) return "You're on hold";
    if (inQueue) {
      if (session == SessionStatus.paused) return 'Queue paused';
      if (token.isNextUp || ahead == 0) return "You're next";
      return '$ahead ahead · ${Fmt.wait(pos!.waitMinutes)}';
    }
    if (!isToday) return Fmt.relativeDay(token.date);
    return switch (session) {
      SessionStatus.notStarted => "Doctor hasn't started yet",
      SessionStatus.ended => 'Session ended',
      _ => 'Today',
    };
  }

  String get when => isToday ? 'Today · ${DateFormat('h:mm a').format(now)}' : Fmt.shortDay(token.date);
}

class QueueRingCard extends ConsumerWidget {
  const QueueRingCard({super.key, required this.token});
  final Token token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = _RingFacts(ref, token);
    final doctor = ref.watch(doctorProvider(token.doctorId)).value;
    final clinic = ref.watch(clinicProvider(token.clinicId)).value;
    final (chip, chipBg, chipFg) = f.chip;
    final who = '${doctor?.name ?? ''}${clinic == null ? '' : ' · ${clinic.name}'}';

    return Semantics(
      button: true,
      label: 'Token ${token.label} for ${token.patientSnapshot.name} with $who. $chip. ${f.line}. ${f.when}',
      excludeSemantics: true,
      onTap: () => context.push('/token/${token.id}'),
      child: Padding(
        padding: const EdgeInsets.only(bottom: Gap.md),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppColors.border),
            gradient: const LinearGradient(
              begin: Alignment(-0.4, -1),
              end: Alignment(0.4, 1),
              colors: [AppColors.surface, AppColors.cream],
            ),
            boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.10), blurRadius: 30, offset: const Offset(0, 14))],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => context.push('/token/${token.id}'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(children: [
                  Row(children: [
                    _LiveChip(label: chip, bg: chipBg, fg: chipFg, pulsing: chip == 'Live now'),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(f.when,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.labelSmall.copyWith(fontWeight: FontWeight.w600)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  _Ring(facts: f),
                  if (f.inQueue) _Bubbles(facts: f),
                  const SizedBox(height: Gap.md),
                  Text(token.patientSnapshot.name,
                      textAlign: TextAlign.center, style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                  Text(who, textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A status pill; "Live now" has a softly pulsing dot.
class _LiveChip extends StatefulWidget {
  const _LiveChip({required this.label, required this.bg, required this.fg, required this.pulsing});
  final String label;
  final Color bg;
  final Color fg;
  final bool pulsing;

  @override
  State<_LiveChip> createState() => _LiveChipState();
}

class _LiveChipState extends State<_LiveChip> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_LiveChip old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (!widget.pulsing || MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _c.value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: widget.bg, borderRadius: BorderRadius.circular(Radii.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (widget.pulsing) ...[
            SizedBox.square(
              dimension: 8,
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, _) => Stack(clipBehavior: Clip.none, children: [
                  const DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle), child: SizedBox.expand()),
                  if (_c.isAnimating)
                    Positioned.fill(
                      child: Transform.scale(
                        scale: 0.6 + 1.8 * _c.value,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                              color: AppColors.primarySoft.withValues(alpha: 0.9 * (1 - _c.value)), shape: BoxShape.circle),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(width: 7),
          ],
          Text(widget.label, style: AppText.labelSmall.copyWith(color: widget.fg, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// The ring draws in when the tab opens (board P14).
class _Ring extends StatelessWidget {
  const _Ring({required this.facts});
  final _RingFacts facts;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final called = facts.called;
    final color = called ? AppColors.info : AppColors.primary;
    return LayoutBuilder(builder: (context, box) {
      final size = math.min(216.0, box.maxWidth);
      return SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? facts.fill : 0, end: facts.fill),
          duration: still ? Duration.zero : const Duration(milliseconds: 1400),
          curve: Curves.easeOutCubic,
          builder: (_, value, child) => CustomPaint(
            painter: _RingPainter(value: value, colors: called ? const [AppColors.info, AppColors.infoDark] : const [AppColors.primaryLight, AppColors.primary]),
            child: child,
          ),
          child: Center(
            child: SizedBox(
              width: size - 52,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: size - 40),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('YOUR TOKEN', style: AppText.labelSmall.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6)),
                    Text(facts.token.label, style: AppText.tokenDisplaySmall.copyWith(fontSize: 52, color: color, height: 1.05)),
                    const SizedBox(height: 6),
                    Container(
                      constraints: BoxConstraints(maxWidth: size - 60),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: called ? AppColors.infoContainer : AppColors.primaryContainer,
                          borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text(facts.line,
                          textAlign: TextAlign.center,
                          style: AppText.labelSmall.copyWith(fontSize: 13, color: color, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.value, required this.colors});
  final double value;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final s = size.width / 216;
    final r = 92 * s;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16 * s
      ..color = AppColors.border;
    canvas.drawCircle(c, r, track);
    // Four small gaps, at the quarters.
    final tick = Paint()
      ..color = AppColors.background
      ..strokeWidth = 3 * s;
    for (var i = 0; i < 4; i++) {
      final d = Offset(math.cos(i * math.pi / 2), math.sin(i * math.pi / 2));
      canvas.drawLine(c + d * (r - 8 * s), c + d * (r + 8 * s), tick);
    }
    if (value <= 0) return;
    final rect = Rect.fromCircle(center: c, radius: r);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16 * s
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.colors != colors;
}

/// Now serving, the tokens ahead and "You". With more than three ahead, the
/// first two and how many more.
class _Bubbles extends StatelessWidget {
  const _Bubbles({required this.facts});
  final _RingFacts facts;

  @override
  Widget build(BuildContext context) {
    final t = facts.token;
    final day = facts.pos!.day;
    final serving = day.currentToken > 0 && day.currentToken != t.number ? day.currentToken : null;
    // A patient who checked in again after being skipped is next, whatever the numbers say.
    final waiting = t.isNextUp ? const <int>[] : (day.activeNumbers.where((n) => n < t.number && n != serving).toList()..sort());
    final ahead = [?serving, ...waiting];
    final shown = ahead.length <= 3
        ? [for (final n in ahead) '${t.tokenPrefix}-$n']
        : ['${t.tokenPrefix}-${ahead[0]}', '${t.tokenPrefix}-${ahead[1]}', '+${ahead.length - 2}'];

    Widget bubble(String text, {required Color bg, required Color fg, double size = 38, Border? border}) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: border),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Text(text, style: AppText.labelSmall.copyWith(fontSize: 11, color: fg, fontWeight: FontWeight.w700)),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < shown.length; i++) ...[
            i == 0 && serving != null
                ? bubble(shown[i], bg: AppColors.primary, fg: AppColors.onPrimary)
                : bubble(shown[i], bg: AppColors.primaryContainer, fg: AppColors.primary),
            Container(width: 10, height: 2, margin: const EdgeInsets.symmetric(horizontal: 6), color: AppColors.borderStrong),
          ],
          bubble('You',
              bg: AppColors.cream, fg: AppColors.primary, size: 42, border: Border.all(color: AppColors.primary, width: 2.5)),
        ]),
      ),
    );
  }
}

/// Any other active token: a small ring with the number, the patient, doctor,
/// clinic and day, and a status chip.
class _MiniTokenRow extends ConsumerWidget {
  const _MiniTokenRow({required this.token});
  final Token token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = _RingFacts(ref, token);
    final doctor = ref.watch(doctorProvider(token.doctorId)).value;
    final clinic = ref.watch(clinicProvider(token.clinicId)).value;
    final (chip, chipBg, chipFg) = f.chip;
    final doc = (doctor?.name ?? '').split(' ').take(2).join(' ');
    final sub = [doc, if (clinic != null) clinic.name, f.isToday ? 'Today' : Fmt.shortDay(token.date)].join(' · ');

    return Semantics(
      button: true,
      label: 'Token ${token.label}, ${token.patientSnapshot.name}, $sub. $chip',
      excludeSemantics: true,
      onTap: () => context.push('/token/${token.id}'),
      child: Padding(
        padding: const EdgeInsets.only(bottom: Gap.md),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: AppColors.border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/token/${token.id}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gap.md),
              child: Row(children: [
                SizedBox.square(
                  dimension: 46,
                  child: CustomPaint(
                    painter: _SmallRingPainter(value: f.fill, color: f.called ? AppColors.info : AppColors.primary),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: FittedBox(
                          child: Text(token.label,
                              style: AppText.labelSmall.copyWith(color: AppColors.primary, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(token.patientSnapshot.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
                    Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.labelSmall),
                  ]),
                ),
                const SizedBox(width: Gap.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text(chip, style: AppText.labelSmall.copyWith(fontSize: 11, color: chipFg, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallRingPainter extends CustomPainter {
  const _SmallRingPainter({required this.value, required this.color});
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 4);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = AppColors.border;
    canvas.drawOval(rect, p);
    if (value <= 0) return;
    canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * value,
        false,
        p
          ..color = color
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_SmallRingPainter old) => old.value != value || old.color != color;
}

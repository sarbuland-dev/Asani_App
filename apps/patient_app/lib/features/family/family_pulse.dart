import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'family_summary.dart';

/// The moving parts of the family card (board P13, D-99). Every animation reads
/// [time], the seconds since the card appeared.

double _part(double time, double from, double to) => ((time - from) / (to - from)).clamp(0.0, 1.0);

/// "Family pulse" with a beating heart.
class PulseChip extends StatelessWidget {
  const PulseChip({super.key, required this.label, required this.time});
  final String label;
  final ValueListenable<double> time;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: AppColors.primaryContainer, borderRadius: BorderRadius.circular(Radii.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ValueListenableBuilder<double>(
            valueListenable: time,
            builder: (_, t, child) => Transform.scale(scale: lubDub(t, 1.2, 0.3), child: child),
            child: const Icon(Icons.favorite_rounded, size: 12, color: AppColors.primary),
          ),
          const SizedBox(width: 5),
          Text(label, style: AppText.labelSmall.copyWith(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// One beat per member, with the avatar, name and visits under each beat. Up to
/// four fill the card; with more the chart scrolls sideways.
class PulseChart extends StatelessWidget {
  const PulseChart({super.key, required this.members, required this.time, required this.still});

  /// Already sorted: the first has the most visits.
  final List<MemberVisits> members;
  final ValueListenable<double> time;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final n = members.length;
    return LayoutBuilder(builder: (context, box) {
      final slot = box.maxWidth / (n <= 4 ? n : 4.4);
      final width = slot * n;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: n <= 4 ? const NeverScrollableScrollPhysics() : null,
        child: SizedBox(
          width: width,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size(width, 112),
                  painter: _ChartPainter(visits: [for (final m in members) m.visits], time: time, still: still),
                ),
              ),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < n; i++)
                SizedBox(
                  width: slot,
                  // Pops up as the line reaches this member's beat.
                  child: _PopUp(time: time, at: 0.3 + 2.4 * (i + 0.5) / n, child: _label(members[i], i)),
                ),
            ]),
          ]),
        ),
      );
    });
  }

  Widget _label(MemberVisits m, int i) {
    final first = m.name.trim().split(RegExp(r'\s+')).first;
    final none = m.visits == 0;
    final visits = none ? 'No visits' : '${m.visits} ${m.visits == 1 ? 'visit' : 'visits'}';
    return Semantics(
      label: '$first: $visits',
      excludeSemantics: true,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        MemberDot(name: m.name, color: none ? AppColors.border : memberColor(i)),
        const SizedBox(height: 2),
        Text(first,
            style: AppText.labelSmall
                .copyWith(fontWeight: FontWeight.w700, color: none ? AppColors.textSecondary : AppColors.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        Text(visits, style: AppText.labelSmall.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}

class _PopUp extends StatelessWidget {
  const _PopUp({required this.time, required this.at, required this.child});
  final ValueListenable<double> time;
  final double at;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: time,
        child: child,
        builder: (_, t, child) {
          final p = _part(t, at, at + 0.45);
          return Opacity(
            opacity: p,
            child: Transform.translate(offset: Offset(0, 6 * (1 - Curves.easeOutBack.transform(p))), child: child),
          );
        },
      );
}

void _grid(Canvas canvas, Size size) {
  canvas.save();
  canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)));
  final line = Paint()
    ..color = AppColors.cream
    ..strokeWidth = 1;
  for (var x = 0.0; x <= size.width; x += 16) {
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
  }
  for (var y = 0.0; y <= size.height; y += 16) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
  }
  canvas.restore();
}

Paint _stroke(double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// The first [fraction] of [path].
Path _drawn(Path path, double fraction) {
  final out = Path();
  final metrics = path.computeMetrics().toList();
  var left = metrics.fold(0.0, (sum, PathMetric m) => sum + m.length) * fraction;
  for (final m in metrics) {
    out.addPath(m.extractPath(0, math.min(left, m.length)), Offset.zero);
    left -= m.length;
    if (left <= 0) break;
  }
  return out;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.visits, required this.time, required this.still}) : super(repaint: time);
  final List<int> visits;
  final ValueListenable<double> time;
  final bool still;

  static const _base = 92.0;

  Path _line(Size size) {
    final slot = size.width / visits.length;
    final most = math.max(1, visits.reduce(math.max));
    final k = math.min(1.0, slot / 60);
    final path = Path()..moveTo(0, _base);
    for (var i = 0; i < visits.length; i++) {
      final cx = slot * (i + 0.5);
      double x(double dx) => cx + dx * k;
      if (visits[i] == 0) {
        // No beat, only a small ripple.
        path
          ..lineTo(x(-16), _base)
          ..quadraticBezierTo(x(-8), _base - 4, x(0), _base)
          ..quadraticBezierTo(x(8), _base + 4, x(16), _base);
        continue;
      }
      final share = visits[i] / most;
      path
        ..lineTo(x(-22), _base)
        ..quadraticBezierTo(x(-17), _base - 6, x(-12), _base)
        ..lineTo(x(-6), _base)
        ..lineTo(x(0), _base - 12 - 75 * share)
        ..lineTo(x(6), _base + 7 + 7 * share)
        ..lineTo(x(11), _base)
        ..quadraticBezierTo(x(19), _base - 7, x(27), _base);
    }
    return path..lineTo(size.width - 6, _base);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    _grid(canvas, size);
    final path = _line(size);
    final n = visits.length;
    final shader = LinearGradient(
      colors: [
        for (var i = 0; i < n; i++) ...[
          visits[i] == 0 ? AppColors.borderStrong : memberColor(i),
          visits[i] == 0 ? AppColors.borderStrong : memberColor(i),
        ],
      ],
      stops: [
        for (var i = 0; i < n; i++) ...[(i + 0.2) / n, (i + 0.8) / n],
      ],
    ).createShader(Offset.zero & size);

    final shade = _part(t, 1.9, 2.7);
    if (shade > 0) {
      final area = Path.from(path)
        ..lineTo(size.width - 6, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.primaryLight.withValues(alpha: 0.22 * shade),
              AppColors.primaryLight.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size),
      );
    }

    final draw = Curves.easeInOut.transform(_part(t, 0.3, 2.7));
    if (draw > 0) canvas.drawPath(_drawn(path, draw), _stroke(3.5)..shader = shader);

    // A glow runs along the finished line every 3.2 s.
    if (!still && t > 2.9) {
      final metric = path.computeMetrics().first;
      final run = ((t - 2.9) % 3.2) / 3.2;
      final at = run * (metric.length + 60) - 60;
      final piece = metric.extractPath(math.max(0, at), math.min(metric.length, at + 60));
      canvas.drawPath(
          piece,
          _stroke(7)
            ..color = AppColors.lime.withValues(alpha: 0.7)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawPath(piece, _stroke(2)..color = AppColors.surface);
    }

    if (t >= 2.7) {
      final blink = still || (t % 1.2) < 0.6 ? 1.0 : 0.25;
      canvas.drawCircle(Offset(size.width - 6, _base), 4.5, Paint()..color = AppColors.primary.withValues(alpha: blink));
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => !listEquals(old.visits, visits) || old.still != still;
}

/// Nobody has a visit yet: the line loops into a beating heart, the family's
/// avatars ring in turn and a tips card changes every 4 s. No Book button here.
class NoVisitsPulse extends StatelessWidget {
  const NoVisitsPulse({super.key, required this.members, required this.time, required this.still});
  final List<MemberVisits> members;
  final ValueListenable<double> time;
  final bool still;

  static const _tips = [
    (Icons.monitor_heart_outlined, 'Each visit adds a beat for that member here.'),
    (Icons.group_outlined, 'One account books tokens for the whole family.'),
    (Icons.notifications_none_rounded, 'You get a heads-up when your turn is near.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExcludeSemantics(
        child: AspectRatio(
          aspectRatio: 3,
          child: RepaintBoundary(child: CustomPaint(painter: _HeartPainter(time: time))),
        ),
      ),
      const SizedBox(height: 2),
      Text("Your family's pulse starts with the first visit",
          textAlign: TextAlign.center, style: AppText.labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
      const SizedBox(height: Gap.sm),
      LayoutBuilder(builder: (context, box) {
        final n = members.length;
        final slot = box.maxWidth / (n <= 4 ? n : 4.4);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: n <= 4 ? const NeverScrollableScrollPhysics() : null,
          clipBehavior: n <= 4 ? Clip.none : Clip.hardEdge,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < n; i++) SizedBox(width: slot, child: _PopUp(time: time, at: 2.9 + 0.15 * i, child: _member(i))),
          ]),
        );
      }),
      const SizedBox(height: 10),
      ValueListenableBuilder<double>(valueListenable: time, builder: (context, t, _) => _tip(still ? 0 : t)),
    ]);
  }

  Widget _member(int i) {
    final first = members[i].name.trim().split(RegExp(r'\s+')).first;
    return Semantics(
      label: '$first: no visits yet',
      excludeSemantics: true,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ValueListenableBuilder<double>(
          valueListenable: time,
          child: MemberDot(name: members[i].name, color: memberColor(i)),
          builder: (_, t, child) {
            // One ring at a time, 1.4 s apart.
            final p = still || t < 3.2 ? -1.0 : ((t - 3.2 - 1.4 * i) % (1.4 * members.length)) / 1.4;
            return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              if (p >= 0 && p < 1)
                Transform.scale(
                  scale: 1 + 0.45 * p,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 1 - p), width: 2)),
                  ),
                ),
              child!,
            ]);
          },
        ),
        const SizedBox(height: 3),
        Text(first, style: AppText.labelSmall.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  Widget _tip(double t) {
    // A finished, still card (later opens) keeps cycling from its own time.
    final index = (t ~/ 4) % _tips.length;
    final (icon, text) = _tips[still ? 0 : index];
    return Column(children: [
      Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: AnimatedSwitcher(
          duration: still ? Duration.zero : const Duration(milliseconds: 350),
          child: Row(key: ValueKey(text), children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: AppColors.primaryContainer, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 17, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppText.labelSmall.copyWith(color: AppColors.textPrimary))),
          ]),
        ),
      ),
      const SizedBox(height: 7),
      ExcludeSemantics(
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < _tips.length; i++)
            Container(
              width: i == (still ? 0 : index) ? 16 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              decoration: BoxDecoration(
                color: i == (still ? 0 : index) ? AppColors.primary : AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _HeartPainter extends CustomPainter {
  _HeartPainter({required this.time}) : super(repaint: time);
  final ValueListenable<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    _grid(canvas, size);
    // Drawn on the board's 312 x 104 and scaled to the card.
    canvas.scale(size.width / 312, size.height / 104);

    final fill = _part(t, 2.6, 3.2);
    if (fill > 0) {
      final beat = t < 3.2 ? 1.0 : lubDub(t - 3.2, 1.4, 0.12);
      canvas.save();
      canvas.translate(156, 55);
      canvas.scale(beat);
      canvas.translate(-156, -55);
      canvas.drawPath(
        Path()
          ..moveTo(156, 88)
          ..cubicTo(120, 66, 112, 42, 126, 30)
          ..cubicTo(138, 20, 152, 28, 156, 38)
          ..cubicTo(160, 28, 174, 20, 186, 30)
          ..cubicTo(200, 42, 192, 66, 156, 88)
          ..close(),
        Paint()..color = AppColors.primaryContainer.withValues(alpha: fill),
      );
      canvas.restore();
    }

    final draw = Curves.easeInOut.transform(_part(t, 0.2, 3.0));
    if (draw <= 0) return;
    final line = Path()
      ..moveTo(0, 76)
      ..lineTo(100, 76)
      ..lineTo(108, 56)
      ..lineTo(116, 88)
      ..lineTo(122, 76)
      ..lineTo(140, 76)
      ..cubicTo(130, 60, 118, 40, 128, 30)
      ..cubicTo(138, 20, 152, 28, 156, 38)
      ..cubicTo(160, 28, 174, 20, 184, 30)
      ..cubicTo(194, 40, 182, 60, 172, 76)
      ..lineTo(190, 76)
      ..lineTo(196, 66)
      ..lineTo(202, 84)
      ..lineTo(208, 76)
      ..lineTo(312, 76);
    canvas.drawPath(_drawn(line, draw), _stroke(3)..color = AppColors.primary);
  }

  @override
  bool shouldRepaint(_HeartPainter old) => false;
}

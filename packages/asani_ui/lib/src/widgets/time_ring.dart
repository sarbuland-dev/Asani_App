import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// A break drawn as a gap in the ring (D-96, D-97, board P3c).
class RingBreak {
  const RingBreak(this.start, this.end, {this.jumma = false});
  final int start, end; // minutes since midnight
  final bool jumma;
}

enum RingMode { notStarted, running, onBreak, ended, leave }

/// The doctor's day as a 12-hour face (board P3, P3c): the working time as a soft track, the part that has passed in
/// green, breaks as gold-edged gaps with a moon (Jumma) or cup (lunch), a white "now" dot, and the time that matters
/// in the middle. Minutes are since midnight (PKT). Drawn on a 96-unit face and scaled to [size].
class DoctorRing extends StatefulWidget {
  const DoctorRing({
    super.key,
    required this.start,
    required this.end,
    this.breaks = const [],
    required this.nowMinutes,
    required this.mode,
    required this.centerText,
    this.centerLabel = '',
    this.size = 96,
  });

  final int start, end, nowMinutes;
  final List<RingBreak> breaks;
  final RingMode mode;
  final String centerText, centerLabel;
  final double size;

  @override
  State<DoctorRing> createState() => _DoctorRingState();
}

class _DoctorRingState extends State<DoctorRing> with SingleTickerProviderStateMixin {
  late final AnimationController _halo = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations;
    if (widget.mode == RingMode.running && !still) {
      if (!_halo.isAnimating) _halo.repeat();
    } else {
      _halo.stop();
    }
  }

  @override
  void didUpdateWidget(DoctorRing old) {
    super.didUpdateWidget(old);
    didChangeDependencies();
  }

  @override
  void dispose() {
    _halo.dispose();
    super.dispose();
  }

  static const _r = 36.0;
  static Offset _at(double minutes, double radius) {
    final a = (minutes % 720) / 720 * 2 * math.pi - math.pi / 2;
    return Offset(48 + math.cos(a) * radius, 48 + math.sin(a) * radius);
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.size / 96;
    return Semantics(
      label: '${widget.centerText} ${widget.centerLabel}'.trim(),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(clipBehavior: Clip.none, children: [
          AnimatedBuilder(
            animation: _halo,
            builder: (_, _) => CustomPaint(
              size: Size.square(widget.size),
              painter: _RingPainter(widget, _halo.value),
            ),
          ),
          for (final b in widget.breaks)
            Positioned(
              left: (_at((b.start + b.end) / 2, _r).dx - 8) * k,
              top: (_at((b.start + b.end) / 2, _r).dy - 8) * k,
              child: SizedBox.square(
                dimension: 16 * k,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: widget.mode == RingMode.onBreak && b.start <= widget.nowMinutes && widget.nowMinutes < b.end ? const Color(0xFF9A7A3F) : const Color(0xFFC2A26B), shape: BoxShape.circle),
                  child: Icon(b.jumma ? Icons.dark_mode_rounded : Icons.coffee_rounded, size: 10 * k, color: const Color(0xFFFFF8EA)),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.w, this.halo) : super(repaint: null);
  final DoctorRing w;
  final double halo;

  static const _r = 36.0;
  static const _c = Offset(48, 48);
  static double _a(num m) => (m % 720) / 720 * 2 * math.pi - math.pi / 2;
  static double _sweep(num from, num to) => (to - from) / 720 * 2 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final rect = Rect.fromCircle(center: _c, radius: _r);
    Paint stroke(Color c, double width, {StrokeCap cap = StrokeCap.butt}) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = cap;

    // Hour dots: 12, with the four quarters larger.
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6 - math.pi / 2;
      canvas.drawCircle(_c + Offset(math.cos(a), math.sin(a)) * 45, i % 3 == 0 ? 1.6 : 1, Paint()..color = i % 3 == 0 ? const Color(0xFF9AA39F) : const Color(0xFFC9C2B0));
    }

    if (w.mode == RingMode.leave) {
      const dashes = 24;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(rect, i * 2 * math.pi / dashes, math.pi / dashes, false, stroke(const Color(0xFFC9C2B0), 6));
      }
      _centre(canvas, w.centerText, w.centerLabel, AppColors.textSecondary, 13);
      return;
    }

    canvas.drawCircle(_c, _r, stroke(AppColors.cream, 8));
    final dim = w.mode == RingMode.ended;

    // Working segments between the breaks.
    final cuts = [...w.breaks]..sort((a, b) => a.start.compareTo(b.start));
    final segs = <(int, int)>[];
    var from = w.start;
    for (final b in cuts) {
      if (b.start > from) segs.add((from, b.start));
      from = b.end;
    }
    if (w.end > from) segs.add((from, w.end));

    final track = stroke(const Color(0xFFC6D8D2).withValues(alpha: dim ? 0.6 : 1), 8, cap: StrokeCap.round);
    for (final (s, e) in segs) {
      canvas.drawArc(rect, _a(s), _sweep(s, e), false, track);
    }

    // What has passed, in green (with a soft glow).
    final done = dim ? w.end : w.nowMinutes.clamp(w.start, w.end);
    if (w.mode != RingMode.notStarted) {
      final green = Paint()
        ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2E7D6F), Color(0xFF004741)]).createShader(const Rect.fromLTWH(0, 0, 96, 96))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round;
      final glow = stroke(const Color(0xFF5E9A8F).withValues(alpha: 0.55), 8, cap: StrokeCap.round)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);
      for (final (s, e) in segs) {
        if (done <= s) continue;
        final upTo = math.min(done, e);
        if (!dim) canvas.drawArc(rect, _a(s), _sweep(s, upTo), false, glow);
        canvas.drawArc(rect, _a(s), _sweep(s, upTo), false, green..color = Colors.white.withValues(alpha: dim ? 0.55 : 1));
      }
    }

    // Breaks: a light gap with a gold line along it.
    for (final b in cuts) {
      final now = w.mode == RingMode.onBreak && b.start <= w.nowMinutes && w.nowMinutes < b.end;
      canvas.drawArc(rect, _a(b.start), _sweep(b.start, b.end), false, stroke(now ? const Color(0xFFFFF3D6) : const Color(0xFFFFF8EA), now ? 10 : 8));
      canvas.drawArc(rect, _a(b.start), _sweep(b.start, b.end), false, stroke((now ? const Color(0xFF9A7A3F) : const Color(0xFFC2A26B)).withValues(alpha: 0.9), 2));
    }

    // The now dot.
    if (w.mode == RingMode.running || w.mode == RingMode.onBreak) {
      final m = w.nowMinutes.clamp(w.start, w.end).toDouble();
      final p = _c + Offset(math.cos(_a(m)), math.sin(_a(m))) * _r;
      if (w.mode == RingMode.running && halo > 0) {
        canvas.drawCircle(p, 6 * (0.8 + 1.4 * halo), Paint()..color = const Color(0xFF004741).withValues(alpha: 0.3 * (1 - halo)));
      }
      final onBreak = w.mode == RingMode.onBreak;
      canvas.drawCircle(p, onBreak ? 4.5 : 5.5, Paint()..color = Colors.white);
      canvas.drawCircle(p, onBreak ? 4.5 : 5.5, stroke(onBreak ? const Color(0xFF9A7A3F) : const Color(0xFF004741), 2.5));
    }

    final small = w.centerText.length > 5;
    _centre(canvas, w.centerText, w.centerLabel, w.mode == RingMode.onBreak ? const Color(0xFF7A5A22) : AppColors.primary, small ? 13 : 16);
  }

  void _centre(Canvas canvas, String text, String label, Color color, double size) {
    final big = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, fontFamily: 'Inter')),
      textDirection: TextDirection.ltr,
    )..layout();
    big.paint(canvas, Offset(48 - big.width / 2, (label.isEmpty ? 48 : 50) - big.height / 2 - (label.isEmpty ? 0 : 1)));
    if (label.isNotEmpty) {
      final small = TextPainter(
        text: TextSpan(text: label, style: const TextStyle(fontSize: 7.5, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.textSecondary, fontFamily: 'Inter')),
        textDirection: TextDirection.ltr,
      )..layout();
      small.paint(canvas, Offset(48 - small.width / 2, 61 - small.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => true;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/colors.dart';
import 'replay_on_show.dart';

/// A break drawn as a gold bead (D-96, D-97, board P3c).
class RingBreak {
  const RingBreak(this.start, this.end, {this.jumma = false});
  final int start, end; // minutes since midnight
  final bool jumma;
}

enum RingMode { notStarted, running, onBreak, ended, leave }

/// The day as a 12-hour face cut into one bead per hour (D-101, board P3 / P3c): hours that have passed are dark
/// green, the current hour fills up, hours to come are pale, breaks are gold beads with a moon (Jumma) or cup (lunch).
/// A white "now" dot sits on the ring and the time that matters is in the middle. Minutes are since midnight (PKT).
/// On open (and every time the screen is shown again, D-102) the beads pop in one by one clockwise; after that only
/// the current-hour bead glows softly and the now dot pulses. Drawn on a 96-unit face and scaled to [size].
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
    this.numbers = const [],
  });

  final int start, end, nowMinutes;
  final List<RingBreak> breaks;
  final RingMode mode;
  final String centerText, centerLabel;
  final double size;

  /// Hour numbers drawn just inside the ring (12-hour face), e.g. [9, 12, 3, 6]. Empty: start and end hour.
  final List<int> numbers;

  @override
  State<DoctorRing> createState() => _DoctorRingState();
}

class _DoctorRingState extends State<DoctorRing> with TickerProviderStateMixin, ReplayOnShow {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  late final AnimationController _halo = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  bool _started = false;

  @override
  void onHidden() {
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _in.value = 0;
  }

  @override
  void onShown() => _play();

  void _play() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _in.value = 1;
    } else {
      _in.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!_started) {
      _started = true;
      _play();
    }
    if (still) _in.value = 1;
    if (!still && (widget.mode == RingMode.running || widget.mode == RingMode.onBreak)) {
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
    _in.dispose();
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
          // On its own layer: the halo repaints without repainting the card round it.
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_in, _halo]),
              builder: (_, _) => CustomPaint(
                size: Size.square(widget.size),
                painter: _RingPainter(widget, _in.value, _halo.value),
              ),
            ),
          ),
          if (widget.mode != RingMode.leave)
            for (final b in widget.breaks)
              Positioned(
                left: (_at((b.start + b.end) / 2, _r).dx - 8) * k,
                top: (_at((b.start + b.end) / 2, _r).dy - 8) * k,
                child: AnimatedBuilder(
                  animation: _in,
                  builder: (_, child) => Opacity(opacity: Curves.easeOut.transform(((_in.value - 0.55) / 0.3).clamp(0.0, 1.0)), child: child),
                  child: SizedBox.square(
                    dimension: 16 * k,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: widget.mode == RingMode.onBreak && b.start <= widget.nowMinutes && widget.nowMinutes < b.end
                              ? const Color(0xFF9A7A3F)
                              : const Color(0xFFC2A26B),
                          shape: BoxShape.circle),
                      child: Icon(b.jumma ? Icons.dark_mode_rounded : Icons.coffee_rounded, size: 10 * k, color: const Color(0xFFFFF8EA)),
                    ),
                  ),
                ),
              ),
        ]),
      ),
    );
  }
}

enum _Kind { pale, done, brk }

class _Bead {
  const _Bead(this.a0, this.a1, this.kind, {this.now = false});
  final double a0, a1; // degrees, 0 = top, clockwise
  final _Kind kind;
  final bool now;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.w, this.pop, this.halo);
  final DoctorRing w;
  final double pop; // 0..1 entry
  final double halo; // 0..1 loop

  static const _r = 36.0;
  static const _c = Offset(48, 48);
  static const _gap = 1.8; // degrees cut off an end that sits on an hour line

  static double _rad(double deg) => (deg - 90) * math.pi / 180;

  /// Cuts [s, e) at the hour lines and gives a bead for each piece.
  static List<_Bead> _pieces(int s, int e, _Kind kind, {int? done}) {
    final out = <_Bead>[];
    var a = s;
    while (a < e) {
      final next = math.min(e, (a ~/ 60 + 1) * 60);
      final a0 = a / 2 + (a % 60 == 0 ? _gap : 0);
      final a1 = next / 2 - (next % 60 == 0 ? _gap : 0);
      if (a1 > a0) {
        if (kind == _Kind.done) {
          if (done != null && done > a) {
            final upTo = math.min(done, next);
            out.add(_Bead(a0, upTo == next ? a1 : upTo / 2, _Kind.done, now: upTo < next));
          }
        } else {
          out.add(_Bead(a0, a1, kind));
        }
      }
      a = next;
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final rect = Rect.fromCircle(center: _c, radius: _r);
    Paint stroke(Color c, double width, {StrokeCap cap = StrokeCap.butt}) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = cap;
    void arc(double a0, double a1, Paint p) => canvas.drawArc(rect, _rad(a0), (a1 - a0) * math.pi / 180, false, p);

    // Hour dots outside: 12, with the four quarters larger.
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6 - math.pi / 2;
      canvas.drawCircle(_c + Offset(math.cos(a), math.sin(a)) * 45, i % 3 == 0 ? 1.6 : 1, Paint()..color = AppColors.dark ? (i % 3 == 0 ? const Color(0xFF6F9580) : const Color(0xFF235347)) : (i % 3 == 0 ? const Color(0xFF9AA39F) : const Color(0xFFC9C2B0)));
    }

    if (w.mode == RingMode.leave) {
      const dashes = 24;
      for (var i = 0; i < dashes; i++) {
        canvas.drawArc(rect, i * 2 * math.pi / dashes, math.pi / dashes, false, stroke(const Color(0xFFC9C2B0), 6));
      }
      _centre(canvas, w.centerText, w.centerLabel, AppColors.textSecondary, 13);
      return;
    }

    // 12 empty beads, always there.
    final empty = stroke(AppColors.dark ? const Color(0xFF1C433A) : AppColors.raised, 8);
    for (var h = 0; h < 12; h++) {
      arc(h * 30 + _gap, h * 30 + 30 - _gap, empty);
    }

    final dim = w.mode == RingMode.ended;
    final cuts = [...w.breaks]..sort((a, b) => a.start.compareTo(b.start));
    final segs = <(int, int)>[];
    var from = w.start;
    for (final b in cuts) {
      if (b.start > from) segs.add((from, b.start));
      from = b.end;
    }
    if (w.end > from) segs.add((from, w.end));

    final done = dim ? w.end : (w.mode == RingMode.notStarted ? w.start : w.nowMinutes.clamp(w.start, w.end));
    final pale = <_Bead>[for (final (s, e) in segs) ..._pieces(s, e, _Kind.pale)];
    final green = <_Bead>[for (final (s, e) in segs) ..._pieces(s, e, _Kind.done, done: done)];
    final golds = <_Bead>[for (final b in cuts) ..._pieces(b.start, b.end, _Kind.brk)];
    final order = [...pale, ...green, ...golds];
    final total = order.length;

    // Beads pop in one by one (0.07 s apart in the board; here as a share of the entry time).
    double grow(int i) {
      if (total == 0) return 1;
      const each = 0.07 / 1.8;
      final span = 0.45 / 1.8;
      final p = ((pop - i * each) / span).clamp(0.0, 1.0);
      return Curves.easeOutBack.transform(p).clamp(0.0, 1.3);
    }

    final paleColor = (AppColors.dark ? const Color(0xFF2A5C52) : const Color(0xFFC6D8D2)).withValues(alpha: dim ? 0.6 : 1);
    final gradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: AppColors.dark ? [Color(0xFF4B8F7C), Color(0xFF235347)] : [Color(0xFF2E7D6F), Color(0xFF004741)])
        .createShader(const Rect.fromLTWH(0, 0, 96, 96));
    var i = 0;
    for (final b in pale) {
      final g = grow(i++);
      if (g > 0) arc(b.a0, b.a1, stroke(paleColor, 8 * g));
    }
    final glowBeat = 0.65 + 0.35 * (0.5 + 0.5 * math.cos(halo * 2 * math.pi));
    for (final b in green) {
      final g = grow(i++);
      if (g <= 0) continue;
      final soft = b.now ? glowBeat : 1.0;
      if (!dim) {
        arc(b.a0, b.a1, stroke((AppColors.dark ? const Color(0xFF8EB69B) : const Color(0xFF5E9A8F)).withValues(alpha: 0.55 * soft), 8 * g)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4));
      }
      arc(
          b.a0,
          b.a1,
          Paint()
            ..shader = gradient
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8 * g
            ..color = Colors.white.withValues(alpha: (dim ? 0.55 : 1) * soft));
    }
    for (final b in golds) {
      final g = grow(i++);
      if (g <= 0) continue;
      final live = w.mode == RingMode.onBreak && w.breaks.any((x) => x.start <= w.nowMinutes && w.nowMinutes < x.end && b.a0 >= x.start / 2 - 0.1 && b.a1 <= x.end / 2 + 0.1);
      final soft = live ? glowBeat : 1.0;
      arc(b.a0, b.a1, stroke((live ? const Color(0xFFFFF3D6) : const Color(0xFFFFF8EA)).withValues(alpha: soft), (live ? 10 : 8) * g));
      arc(b.a0, b.a1, stroke((live ? const Color(0xFF9A7A3F) : const Color(0xFFC2A26B)).withValues(alpha: 0.9), 2 * g));
    }

    // Hour numbers just inside the ring: the first and last hour of the day, or the ones asked for.
    if (w.size >= 80) {
      final nums = w.numbers.isNotEmpty ? w.numbers : [(w.start ~/ 60) % 12, ((w.end + 59) ~/ 60) % 12];
      final fade = ((pop - 0.5) / 0.4).clamp(0.0, 1.0);
      for (final n in nums.toSet()) {
        final h = n % 12;
        final a = _rad(h * 30.0);
        final p = _c + Offset(math.cos(a), math.sin(a)) * 27;
        final t = TextPainter(
          text: TextSpan(text: '${n == 0 ? 12 : n}', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: (AppColors.dark ? const Color(0xFF6F9580) : const Color(0xFF9AA39F)).withValues(alpha: fade), fontFamily: 'Inter')),
          textDirection: TextDirection.ltr,
        )..layout();
        t.paint(canvas, p - Offset(t.width / 2, t.height / 2));
      }
    }

    // The now dot.
    if (w.mode == RingMode.running || w.mode == RingMode.onBreak) {
      final m = w.nowMinutes.clamp(w.start, w.end).toDouble();
      final p = _c + Offset(math.cos(_rad(m / 2)), math.sin(_rad(m / 2))) * _r;
      final dotIn = ((pop - 0.7) / 0.3).clamp(0.0, 1.0);
      if (w.mode == RingMode.running && halo > 0) {
        canvas.drawCircle(p, 6 * (0.8 + 1.4 * halo), Paint()..color = (AppColors.dark ? const Color(0xFF8EB69B) : const Color(0xFF004741)).withValues(alpha: 0.3 * (1 - halo) * dotIn));
      }
      final onBreak = w.mode == RingMode.onBreak;
      final r = (onBreak ? 4.5 : 5.5) * dotIn;
      canvas.drawCircle(p, r, Paint()..color = AppColors.dark ? const Color(0xFFDAF1DE) : Colors.white);
      canvas.drawCircle(p, r, stroke(onBreak ? const Color(0xFF9A7A3F) : (AppColors.dark ? const Color(0xFF8EB69B) : const Color(0xFF004741)), 2.5));
    }

    final small = w.centerText.length > 5;
    _centre(canvas, w.centerText, w.centerLabel, w.mode == RingMode.onBreak ? (AppColors.dark ? const Color(0xFFF3C98B) : const Color(0xFF7A5A22)) : AppColors.accent, small ? 13 : 16);
  }

  void _centre(Canvas canvas, String text, String label, Color color, double size) {
    final big = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, fontFamily: 'Inter')),
      textDirection: TextDirection.ltr,
    )..layout();
    big.paint(canvas, Offset(48 - big.width / 2, (label.isEmpty ? 48 : 50) - big.height / 2 - (label.isEmpty ? 0 : 1)));
    if (label.isNotEmpty) {
      final small = TextPainter(
        text: TextSpan(text: label, style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.textSecondary, fontFamily: 'Inter')),
        textDirection: TextDirection.ltr,
      )..layout();
      small.paint(canvas, Offset(48 - small.width / 2, 61 - small.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => true;
}

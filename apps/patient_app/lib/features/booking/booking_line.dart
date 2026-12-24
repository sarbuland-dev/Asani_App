import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// Where things stand on the booking page, read from the real layout, so the line always meets them.
class BookingSpots {
  final area = GlobalKey();
  final titles = [GlobalKey(), GlobalKey(), GlobalKey()];
  final slip = GlobalKey();

  /// The text that flies up into the title when the date is confirmed.
  final day = GlobalKey();
  final _picks = <String, GlobalKey>{};

  GlobalKey of(String id) => _picks.putIfAbsent(id, GlobalKey.new);

  Rect? rect(GlobalKey k) {
    final box = k.currentContext?.findRenderObject(), base = area.currentContext?.findRenderObject();
    if (box is! RenderBox || base is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: base) & box.size;
  }

  double? get slipTop => rect(slip)?.top;

  /// Where the end of the line was when it started to move.
  double fromY = -40;
  double lastY = -40;
  bool sameStep = false;
  int? _flying;
  Offset? flyFrom;
  String? _pick;

  void leave({required bool sameStep, int? flyFrom}) {
    fromY = lastY;
    this.sameStep = sameStep;
    _flying = flyFrom;
    final r = flyFrom == null ? null : (flyFrom == 0 ? (_pick == null ? null : rect(of(_pick!))) : rect(day));
    this.flyFrom = r == null ? null : (flyFrom == 0 ? Offset(r.left + 20, r.top + 25) : Offset(r.left, r.center.dy));
    if (this.flyFrom == null) _flying = null;
  }

  bool flying(int title, double t) => _flying == title && t < 1;
}

/// The line of the booking page (board P4): a 15 px tube with an empty track, running down through three circles. It
/// bends to the picked person, then to the picked date, and at the end travels to the token slip.
class BookingLine extends StatelessWidget {
  const BookingLine({
    super.key,
    required this.spots,
    required this.tip,
    required this.go,
    required this.tick,
    required this.step,
    required this.pick,
    required this.flyText,
    required this.child,
  });
  final BookingSpots spots;

  /// Moves the end of the line to its next place.
  final Animation<double> tip;

  /// The way to the slip after Confirm booking.
  final Animation<double> go;

  /// The tick in the slip's circle.
  final Animation<double> tick;
  final int step;

  /// Id of the picked person or date in this step.
  final String? pick;
  final String flyText;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        key: spots.area,
        painter: _LinePainter(this, AppColors.dark),
        foregroundPainter: _TopPainter(this),
        child: child,
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.w, this.dark) : super(repaint: Listenable.merge([w.tip, w.go, w.tick]));
  final BookingLine w;
  final bool dark;

  static const _x = 44.0;

  @override
  void paint(Canvas canvas, Size size) {
    final s = w.spots;
    final nodes = [for (final k in s.titles) s.rect(k)?.center.dy ?? 0.0];
    final page = dark ? AppColors.background : AppColors.surface, empty = AppColors.borderStrong;
    s._pick = w.pick;
    final picked = w.pick == null ? null : s.rect(s.of(w.pick!));
    final slip = s.rect(s.slip);
    final io = LineKit.io, seg = LineKit.seg;

    // ---- the end of the line
    final target = picked?.center.dy ?? nodes[w.step];
    final t = w.tip.value, p = io(t);
    final y = LineKit.mix(s.fromY, target, p);
    s.lastY = y;
    final bent = picked == null ? 0.0 : 1.0;
    final h = s.sameStep ? bent : (t < 0.3 && s.fromY > 0 ? 1 - t / 0.3 : seg(t, 0.72, 1) * bent);
    final reach = picked == null ? 76.0 : math.min(picked.left, 78.0);
    final r = math.min(32.0, math.max(0.0, y)) * h;

    Path way(double end) => Path()
      ..moveTo(_x, -40)
      ..lineTo(_x, end);

    // ---- the whole way to the slip
    LinePath? full;
    if (slip != null) {
      final mid = slip.center.dx, turn = slip.top - 58;
      full = LinePath(LineKit.rounded([const Offset(_x, -40), Offset(_x, turn), Offset(mid, turn), Offset(mid, slip.top)], 32));
    }

    // The empty track, then the full line in it.
    final track = full?.path ?? way(w.step == 2 ? size.height + 20 : math.max(nodes[2], y));
    canvas.drawPath(track, LineKit.stroke(16, empty));
    canvas.drawPath(track, LineKit.stroke(11, page));
    final ink = LineKit.stroke(16);
    if (full != null) {
      final from = nodes[2] + 40;
      canvas.drawPath(full.cut(0, LineKit.mix(from, full.length, io(w.go.value))), ink);
    } else {
      final line = way(y - r);
      if (h > 0) {
        line
          ..quadraticBezierTo(_x, y, _x + r, y)
          ..lineTo(LineKit.mix(_x + r, reach, h), y);
      }
      canvas.drawPath(line, ink);
    }

    // ---- the three circles
    for (var i = 0; i < 3; i++) {
      final reached = full != null || y >= nodes[i] - 14;
      final done = full != null ? (i < 2 ? 1.0 : seg(w.go.value, 0.05, 0.3)) : (i < w.step ? (i == w.step - 1 ? seg(t, 0.2, 0.6) : 1.0) : 0.0);
      _node(canvas, Offset(_x, nodes[i]), reached, done, page, empty);
    }
  }

  static void _node(Canvas canvas, Offset at, bool reached, double done, Color page, Color empty) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final z = done > 0 && done < 1 ? 1 + 0.16 * math.sin(done * math.pi) : 1.0;
    canvas.scale(z);
    canvas.drawCircle(Offset.zero, 14, Paint()..color = done > 0.1 ? LineKit.color : page);
    canvas.drawCircle(Offset.zero, 14, LineKit.stroke(7, reached ? LineKit.color : empty));
    if (done > 0) LinePath.svg('M-6 0L-1.5 5L6.500 -4').draw(canvas, LineKit.stroke(4, AppColors.onFill), done);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

/// Over the page: the flying name or date, and the circle on the slip's top edge.
class _TopPainter extends CustomPainter {
  _TopPainter(this.w) : super(repaint: Listenable.merge([w.tip, w.go, w.tick]));
  final BookingLine w;

  @override
  void paint(Canvas canvas, Size size) {
    final s = w.spots;
    final t = w.tip.value;
    if (s._flying case final i? when t < 1 && s.flyFrom != null) {
      final title = s.rect(s.titles[i]);
      if (title != null) {
        final p = LineKit.io(LineKit.seg(t, 0.1, 0.95));
        final at = Offset.lerp(s.flyFrom!, Offset(78, title.center.dy), p)!;
        LineKit.text(
          canvas,
          w.flyText,
          at,
          AppText.titleMedium.copyWith(
            fontSize: LineKit.mix(i == 0 ? 17 : 13, 19, p),
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: i == 0 ? Color.lerp(AppColors.onFill, AppColors.textPrimary, LineKit.seg(t, 0, 0.25)) : AppColors.textPrimary,
          ),
          align: TextAlign.start,
          maxWidth: math.max(0, size.width - 78 - 90),
        );
      }
    }
    final slip = s.rect(s.slip);
    if (slip != null) {
      _LinePainter._node(canvas, slip.topCenter, w.go.value > 0.93, w.tick.value, AppColors.dark ? AppColors.background : AppColors.surface, AppColors.borderStrong);
    }
  }

  @override
  bool shouldRepaint(_TopPainter old) => true;
}

/// The content of one step: folds open and closed in its place.
class StepBody extends StatelessWidget {
  const StepBody({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: open ? 1 : 0),
        duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 700),
        curve: Curves.easeInOutCubic,
        child: child,
        builder: (context, v, child) => v <= 0
            ? const SizedBox(width: double.infinity)
            : ClipRect(
                clipper: v < 1 ? null : const _NoClip(),
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: v,
                  child: IgnorePointer(ignoring: !open, child: Opacity(opacity: open ? ((v - 0.4) / 0.6).clamp(0.0, 1.0) : (v * 2 - 1).clamp(0.0, 1.0), child: child)),
                ),
              ),
      );
}

class _NoClip extends CustomClipper<Rect> {
  const _NoClip();
  @override
  Rect getClip(Size size) => (Offset.zero & size).inflate(60);
  @override
  bool shouldReclip(_NoClip old) => false;
}

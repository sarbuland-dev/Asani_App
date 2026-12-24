import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import '../token/slip_card.dart';

/// Board P16 (D-109): the line is broken, its two ends hang loose, and the saved token hangs on it by a clip. "Try again"
/// stretches the ends towards each other; when the internet is back they join and the line writes the logo.
///
/// [clock] seconds since the page opened, [pull] 0..1 the ends reaching for each other, [swap] the change from the slip
/// [back] to [front], [end] seconds since the internet came back.
class OfflinePainter extends CustomPainter {
  OfflinePainter({
    required this.clock,
    required this.pull,
    required this.swap,
    required this.end,
    required this.trying,
    required this.front,
    required this.back,
    required this.session,
    required this.stage,
    required this.dark,
  }) : super(repaint: Listenable.merge([clock, pull, swap, end]));
  final Animation<double> clock, pull, swap, end;
  final bool trying;
  final SlipData? front, back;
  final String Function(SlipData) session;

  /// Where the drawing stands: the size of the header before it grows, and the top of the free room in it.
  final (Size, double) stage;
  final bool dark;

  static const _w = 268.0;
  static double _lx(double x) => 195 + (x - 54) * 3;
  static double _ly(double y) => 350 + (y - 52) * 3;

  static Path _enter() => Path()
    ..moveTo(-400, 236)
    ..lineTo(270, 236)
    ..cubicTo(368, 236, 372, 306, _lx(80), _ly(37))
    ..cubicTo(_lx(66), _ly(37.5), _lx(55), _ly(35.5), _lx(43.8), _ly(34.3));
  static final _enterLength = LinePath(_enter()).length;
  static final _logo = LinePath(_enter()
    ..arcToPoint(Offset(_lx(60.9), _ly(62.8)), radius: const Radius.circular(66), largeArc: true, clockwise: false)
    ..lineTo(_lx(62), _ly(34))
    ..lineTo(_lx(62), _ly(64))
    ..cubicTo(_lx(62), _ly(74.7), _lx(66.3), _ly(78), _lx(75), _ly(74))
    ..lineTo(_lx(86), _ly(62)));
  static final _mark = Path()
    ..moveTo(_lx(43.8), _ly(34.3))
    ..arcToPoint(Offset(_lx(60.9), _ly(62.8)), radius: const Radius.circular(66), largeArc: true, clockwise: false)
    ..moveTo(_lx(62), _ly(34))
    ..lineTo(_lx(62), _ly(64))
    ..quadraticBezierTo(_lx(62), _ly(80), _lx(75), _ly(74))
    ..lineTo(_lx(86), _ly(62));

  static Path _curve(List<double> a, double lead) {
    final p = Path()
      ..moveTo(lead, a[1])
      ..lineTo(a[0], a[1]);
    for (var i = 2; i + 5 < a.length; i += 6) {
      p.cubicTo(a[i], a[i + 1], a[i + 2], a[i + 3], a[i + 4], a[i + 5]);
    }
    return p;
  }

  /// The curls pulled out into a straight line.
  static List<double> _straight(List<double> a, double x0, double x1, double p) {
    final n = a.length ~/ 2;
    return [
      for (var i = 0; i < a.length; i++)
        i.isOdd ? LineKit.mix(a[i], 236, p) : LineKit.mix(a[i], x0 + (x1 - x0) * (i ~/ 2) / (n - 1), p),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (base, top) = stage;
    final io = LineKit.io, seg = LineKit.seg, mix = LineKit.mix;
    final w = clock.value, e = end.value, t = 8.7 + e, over = e > 0;
    final empty = front == null;
    // The drawing needs 150..(bottom of the slip) of the board's 390 x 844.
    final high = empty ? 420.0 : 390.0;
    final s = math.min(base.width / 390, math.max(0.1, base.height - top) / high);
    canvas.save();
    canvas.translate(base.width / 2 - 195 * s, top + math.max(0, base.height - top - high * s) / 2 - 158 * s);
    canvas.scale(s);

    final r = math.max(io(pull.value), over ? io(seg(t, 8.7, 9.4)) : 0.0);
    final quiver = trying && pull.value >= 1 ? math.sin(w * 44) * 2.6 : 0.0;
    final sway = math.sin(w * 1.7) * 8 * (1 - r);
    final taut = over ? LineKit.pop(seg(t, 9.45, 9.95)).clamp(0.0, 1.0) : 0.0;
    final j = over ? t - 9.45 : -1.0;
    final twang = j > 0 ? math.sin(j * 26) * math.exp(-j * 5) * 12 : 0.0;
    final x1 = mix(258, 285, r) + quiver * 0.3, x2 = mix(322, over ? 285 : 299, r) - quiver * 0.3;
    final y1 = mix(210, 226, r) + sway + quiver, y2 = mix(238, 226, r) - sway - quiver;
    final a = _straight([-10, 262, 28, 262, 60, 268, 70, 230, 78, 188, 34, 184, 34, 214, 34, 248, 110, 240, 195, 236, 220, 235, 240, mix(228, 230, r), x1, y1], -10, 285, taut);
    final c = _straight([400, 196, 372, 196, 350, 188, 342, 222, 338, 256, 378, 258, 378, 230, 378, 206, mix(348, 330, r), y2 + 2, x2, y2], 400, 285, taut);
    if (j > 0) {
      a[17] += twang;
      a[19] += twang;
      a[25] += twang * 0.4;
      c[c.length - 1] += twang * 0.4;
    }

    final fall = over ? math.pow(seg(t, 9.75, 10.45), 2).toDouble() : 0.0;
    final cy = 236 + (j > 0 ? twang : math.sin(w * 1.7) * 1.5);
    final rot = math.sin(w * 1.25) * 2.6 * (1 - (over ? seg(t, 9.3, 9.6) : 0)) + quiver * 0.35;

    void hang(SlipData? d, double behind, double swing) {
      if (fall >= 1) return;
      canvas.save();
      canvas.translate(195 + swing + fall * 30 * behind, cy + fall * (720 + behind * 40));
      canvas.rotate((rot * (1 + 0.3 * behind) - 6 * behind + fall * (14 - 34 * behind) + swing * 0.05) * math.pi / 180);
      canvas.scale(d == null ? 1.14 : 1);
      _slip(canvas, d, w, io(seg(behind, 0.35, 0.75)));
      canvas.restore();
    }

    final gather = over ? io(seg(t, 9.95, 11.4)) : 0.0;
    final cream = LineKit.stroke(10, AppColors.onPrimary);
    void lines() {
      if (gather <= 0) {
        canvas.drawPath(_curve(a, -400), cream);
        canvas.drawPath(_curve(c, 800), cream);
        return;
      }
      if (gather * 2.2 < 1) canvas.drawLine(const Offset(285, 236), Offset(mix(800, 285, gather * 2.2), 236), cream);
      final done = seg(t, 11.2, 11.75);
      final ink = LineKit.stroke(mix(10, 39, LineKit.pop(seg(t, 11.75, 12.2))), AppColors.onPrimary);
      done >= 1 ? canvas.drawPath(_mark, ink) : canvas.drawPath(_logo.cut(io(done) * _enterLength, mix(675, _logo.length, gather)), ink);
    }

    if (back != null && back != front) {
      final p = io(swap.value), out = math.sin(p * math.pi);
      // The new slip comes forward from behind; half way they change places.
      if (p < 0.5) {
        hang(front, 1 - p, -out * 30);
        lines();
        hang(back, p, out * 250);
      } else {
        hang(back, p, out * 250);
        lines();
        hang(front, 1 - p, -out * 30);
      }
    } else {
      lines();
      hang(front, 0, 0);
    }

    if (fall < 1) {
      canvas.save();
      canvas.translate(195, cy + fall * 720);
      canvas.rotate((rot + fall * 14) * math.pi / 180);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-9, -13, 18, 42), const Radius.circular(6)),
          Paint()..color = dark ? AppColors.textSecondary : AppColors.borderStrong);
      canvas.drawLine(const Offset(-9, 4), const Offset(9, 4), LineKit.stroke(2.5, dark ? AppColors.borderStrong : AppColors.slate));
      canvas.restore();
    }
    canvas.restore();
  }

  static final _shapes = <double, Path>{};
  static Path _shape(double h, double cut) => _shapes.putIfAbsent(
      h,
      () => LineKit.svg('M22 0H${_w - 22}a22 22 0 0 1 22 22V${cut - 11}a11 11 0 0 0 0 22V${h - 22}a22 22 0 0 1 -22 22H22a22 22 0 0 1 -22 -22V${cut + 11}'
          'a11 11 0 0 0 0 -22V22A22 22 0 0 1 22 0Z'));

  /// The slip, hanging from (0, 0).
  void _slip(Canvas canvas, SlipData? d, double w, double veil) {
    final h = d == null ? 252.0 : 262.0, cut = d == null ? 158.0 : 152.0;
    final paper = dark ? AppColors.accent : AppColors.cream, ink = dark ? AppColors.background : AppColors.primary;
    final soft = dark ? AppColors.borderStrong : AppColors.textSecondary;
    canvas.save();
    canvas.translate(-_w / 2, 17);
    canvas.drawPath(_shape(h, cut), Paint()..color = paper);
    LinePath.svg('M22 ${cut}H${_w - 22}').dashed(canvas, LineKit.stroke(2.5, ink.withValues(alpha: 0.28)), 0.1, 8);
    void text(String s, double y, TextStyle style, [double x = 24]) => LineKit.text(canvas, s, Offset(x, y), style, align: TextAlign.start, maxWidth: _w - x - 20);
    text('TOKEN', 38, AppText.labelSmall.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: soft));
    if (d != null) {
      // A long code (A-104) gets a smaller size instead of being cut.
      final size = 80 * math.min(1, 4.4 / math.max(1, d.label.length)).toDouble();
      text(d.label, 92, AppText.displaySmall.copyWith(fontSize: size, height: 1, fontWeight: FontWeight.w800, letterSpacing: -4, color: ink), 20);
      text('${d.patientName} (${d.relation})', 183, AppText.labelLarge.copyWith(fontSize: 17.5, fontWeight: FontWeight.w700, color: ink));
      final small = AppText.labelSmall.copyWith(fontSize: 13.5, fontWeight: FontWeight.w500, color: soft);
      text('${d.doctorName} · ${d.clinicName}', 208, small);
      text(session(d), 229, small);
    } else {
      text('A-', 95, AppText.displaySmall.copyWith(fontSize: 78, height: 1, fontWeight: FontWeight.w800, letterSpacing: -4, color: ink), 20);
      for (var i = 0; i < 2; i++) {
        final blink = (w * 1.1 + i * 0.5) % 2 < 1 ? 1.0 : 0.3;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(146.0 + i * 50, 95), width: 40, height: 18), const Radius.circular(4)),
            Paint()..color = ink.withValues(alpha: blink));
      }
      for (final (y, width) in const [(182.0, 150.0), (207.0, 98.0)]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(24, y, width, 13), const Radius.circular(6.5)), Paint()..color = ink.withValues(alpha: 0.18));
      }
    }
    if (veil > 0) canvas.drawPath(_shape(h, cut), Paint()..color = (dark ? AppColors.textSecondary : AppColors.primarySoft).withValues(alpha: veil * 0.75));
    canvas.restore();
  }

  @override
  bool shouldRepaint(OfflinePainter old) => true;
}

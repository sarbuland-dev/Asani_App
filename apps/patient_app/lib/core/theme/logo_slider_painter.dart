import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// Width ÷ height of the logo slider (board P18: 220 × 84).
const logoSliderAspect = 220 / 84;

/// The knob's way from one side to the other, as a part of the slider's width.
const logoSliderTravel = 136 / 220;

/// Draws the day-and-night logo slider in [rect]: [q] 0 = day (cream knob, forest logo, clouds), 1 = night (forest
/// knob, cream logo, stars). The knob rolls one full turn on the way and changes colour halfway.
void paintLogoSlider(Canvas canvas, Rect rect, double q) {
  final p = q.clamp(0.0, 1.0);
  canvas
    ..save()
    ..translate(rect.left, rect.top)
    ..scale(rect.width / 220);
  const track = Rect.fromLTWH(0, 0, 220, 84);
  final pill = RRect.fromRectAndRadius(track, const Radius.circular(42));
  canvas
    ..save()
    ..clipRRect(pill);
  canvas.drawRect(
      track, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 84), const [Color(0xFFEFE8D8), Color(0xFFDCD3BD)]));
  final cloud = Paint()..color = Colors.white.withValues(alpha: 1 - p);
  for (final (x, y, a, b) in const [(150.0, 33.0, 18.0, 9.0), (162.0, 27.0, 12.0, 10.0), (140.0, 29.0, 9.0, 7.0), (186.0, 59.0, 14.0, 7.0), (196.0, 54.0, 9.0, 8.0)]) {
    canvas.drawOval(Rect.fromCenter(center: Offset(x + 40 * p, y), width: a * 2, height: b * 2), cloud);
  }
  canvas.drawRect(
      track,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(220, 84),
            [const Color(0xFF163832).withValues(alpha: p), const Color(0xFF051F20).withValues(alpha: p)]));
  final star = Paint()..color = const Color(0xFFDAF1DE).withValues(alpha: p);
  for (final (x, y, r) in const [(30.0, 23.0, 2.6), (56.0, 55.0, 2.0), (78.0, 17.0, 2.2), (102.0, 45.0, 2.8), (120.0, 21.0, 1.8), (48.0, 37.0, 1.7), (70.0, 62.0, 2.6)]) {
    canvas.drawCircle(Offset(x, y), r, star);
  }
  // Inner shade at the top: the track is sunk into the card.
  canvas.drawRect(
      track, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 34), const [Color(0x33000000), Color(0x00000000)]));
  canvas.restore();

  final night = p >= .5;
  canvas.translate(42 + 136 * p, 42);
  // Soft sun round the day knob.
  if (p < 1) {
    canvas.drawCircle(Offset.zero, 41, Paint()..color = const Color(0xFFF3D58A).withValues(alpha: .45 * (1 - p)));
  }
  canvas.drawCircle(
      const Offset(0, 4),
      34,
      Paint()
        ..color = const Color(0x59000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5));
  canvas.drawCircle(Offset.zero, 34, Paint()..color = night ? AppColors.primary : AppColors.cream);
  canvas.drawCircle(
      Offset.zero,
      34,
      Paint()
        ..shader = ui.Gradient.radial(
            const Offset(-7, -9), 38, [Colors.white.withValues(alpha: night ? .28 : .35), Colors.white.withValues(alpha: 0)]));
  canvas
    ..rotate(p * 2 * math.pi)
    ..translate(-20, -20);
  AsaniMark.paintOn(canvas, 40, night ? AppColors.cream : AppColors.primary);
  canvas.restore();
}

class LogoSliderPainter extends CustomPainter {
  LogoSliderPainter(this.q) : super(repaint: q);
  final Animation<double> q;

  @override
  void paint(Canvas canvas, Size size) => paintLogoSlider(canvas, Offset.zero & size, q.value);

  @override
  bool shouldRepaint(LogoSliderPainter old) => old.q != q;
}

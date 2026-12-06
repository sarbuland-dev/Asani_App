import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// A 12-hour face with the working time as a green arc and breaks as amber gaps (D-96, D-97).
/// Minutes are since midnight; [breaks] are (start, end) pairs.
class TimeRing extends StatelessWidget {
  const TimeRing({super.key, required this.start, required this.end, this.breaks = const [], this.size = 44, this.child});
  final int start, end;
  final List<(int, int)> breaks;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _Painter(start, end, breaks), child: Center(child: child)),
      );
}

class _Painter extends CustomPainter {
  _Painter(this.start, this.end, this.breaks);
  final int start, end;
  final List<(int, int)> breaks;

  double _a(int m) => (m % 720) / 720 * 2 * math.pi - math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final w = size.width * 0.11;
    final rect = Rect.fromCircle(center: c, radius: size.width / 2 - w);
    canvas.drawCircle(c, rect.width / 2, Paint()..color = AppColors.cream..style = PaintingStyle.stroke..strokeWidth = w);
    canvas.drawArc(
      rect,
      _a(start),
      (end - start).clamp(0, 720) / 720 * 2 * math.pi,
      false,
      Paint()..color = AppColors.primary..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round,
    );
    for (final (s, e) in breaks) {
      if (e <= s) continue;
      canvas.drawArc(rect, _a(s), (e - s) / 720 * 2 * math.pi, false, Paint()..color = AppColors.warning..style = PaintingStyle.stroke..strokeWidth = w);
    }
  }

  @override
  bool shouldRepaint(covariant _Painter old) => old.start != start || old.end != end || old.breaks.toString() != breaks.toString();
}

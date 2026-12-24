import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import 'logo_slider_painter.dart';

/// The line paints the page in its new theme (board P18, D-109). A picture of the old page lies on top; a line leaves the
/// slider's knob, goes up the right side and then left and right down the page, growing as it goes, and wipes the picture
/// away. The slider stays on top.
class LinePaintPainter extends CustomPainter {
  LinePaintPainter({required this.image, required this.slider, required this.toDark, required this.line, required this.progress}) : super(repaint: progress);
  final ui.Image image;
  final Rect slider;
  final bool toDark;

  /// The old theme's line colour.
  final Color line;
  final Animation<double> progress;

  static const duration = Duration(milliseconds: 3600);
  static const _taper = 420.0, _step = 6.0;
  LinePath? _way;

  LinePath _route(Size size) {
    final w = size.width, h = size.height, right = w - 38, knob = slider.left + slider.width * (42 + (toDark ? 136 : 0)) / 220;
    final p = [Offset(knob, slider.center.dy), Offset(right, slider.center.dy)];
    var side = right;
    for (var y = 50.0;; y += 106) {
      final at = math.min(y, h - 40);
      p.add(Offset(side, at));
      side = side == right ? 38 : right;
      p.add(Offset(side, at));
      if (y >= h - 40) break;
    }
    return LinePath(LineKit.rounded(p, 44));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final way = _way ??= _route(size), p = progress.value;
    // Slow at both ends.
    final head = (way.length + _taper) * (p < 0.5 ? p * p * 1.6 + p * 0.2 : 1 - math.pow(1 - p, 2) * 2);
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
    if (head > 0) {
      final clear = Paint()..blendMode = BlendMode.clear;
      if (head > _taper) {
        canvas.drawPath(way.cut(0, head - _taper), LineKit.stroke(176, const Color(0xFF000000))..blendMode = BlendMode.clear);
      }
      // From the thin tip to the full width.
      for (var d = math.max(0.0, head - _taper); d < math.min(head, way.length); d += _step) {
        canvas.drawCircle(way.at(d), 5 + 83 * LineKit.io(LineKit.seg(head - d, 0, _taper)), clear);
      }
    }
    canvas.restore();
    final tip = math.min(head, way.length);
    if (tip > 1 && head < way.length + _taper) canvas.drawPath(way.cut(math.max(0, head - 330), tip), LineKit.stroke(11, line));
    paintLogoSlider(canvas, slider, toDark ? 1 : 0);
  }

  @override
  bool shouldRepaint(LinePaintPainter old) => old.image != image;
}

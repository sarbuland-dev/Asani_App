import 'dart:async';
import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True while the code page plays its ending: the account is ready, but the router waits until the tick is drawn
/// (board P10, D-109).
class LoginEnding extends Notifier<bool> {
  @override
  bool build() => false;
  void hold() => state = true;
  void release() => state = false;
}

final loginEndingProvider = NotifierProvider<LoginEnding, bool>(LoginEnding.new);

/// While the code is checked: the six boxes melt into one line, the line runs to the round place below and writes the
/// logo again and again; a wrong code runs back into the boxes, a right one turns the logo into a tick.
class LoginStagePainter extends CustomPainter {
  LoginStagePainter({required this.go, required this.loop, required this.end, required this.boxes, required this.center})
      : super(repaint: Listenable.merge([go, loop, end]));

  /// 0 boxes … 1 the line is on the logo (1.7 s; backwards after a wrong code).
  final Animation<double> go;

  /// One round of writing the logo.
  final Animation<double> loop;

  /// Seconds since the code was right.
  final Animation<double> end;
  final Rect? Function() boxes;
  final Offset Function(Size size, double scale) center;

  static double scaleFor(Size size) => math.min(size.width / 390, 1.15);

  static double _x(double x) => (x + 2 - 52) * 1.9;
  static double _y(double y) => (y - 54) * 1.9;

  /// The logo round (0, 0) as one line: bowl, then stem.
  static void _logo(Path p, Offset c, double s) {
    Offset at(double x, double y) => c + Offset(_x(x), _y(y)) * s;
    p.arcToPoint(at(60.9, 62.8), radius: Radius.circular(22 * 1.9 * s), largeArc: true, clockwise: false);
    final a = at(62, 34), b = at(62, 64), q = at(62, 80), d = at(75, 74), e = at(86, 62);
    p
      ..lineTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..quadraticBezierTo(q.dx, q.dy, d.dx, d.dy)
      ..lineTo(e.dx, e.dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = go.value;
    if (f <= 0) return;
    final row = boxes();
    if (row == null) return;
    final io = LineKit.io, seg = LineKit.seg, mix = LineKit.mix;
    final s = scaleFor(size), c = center(size, s), dark = AppColors.dark, t = end.value;
    final line = dark ? AppColors.cream : AppColors.primary;

    // ---- the boxes melt together
    final f1 = seg(f, 0, 0.24), merge = io(f1);
    if (f1 < 1) {
      const gap = 8.0;
      final w = (row.width - gap * 5) / 6;
      for (var i = 0; i < 6; i++) {
        final h = mix(row.height, 10, merge);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(row.left + i * (w + gap), row.center.dy - h / 2, w + (i == 5 ? 0 : gap + 1) * merge, h), Radius.circular(mix(14, 5, merge))),
            Paint()..color = Color.lerp(AppColors.raised, line, merge)!);
      }
    }

    // ---- the round place
    final disc = LineKit.pop(seg(f, 0.2, 0.6));
    if (disc > 0) {
      canvas.drawCircle(c, 112 * s * disc, Paint()..color = dark ? AppColors.primary : AppColors.raised);
      canvas.drawCircle(c, 104 * s * disc, LineKit.stroke(1.5, AppColors.accent.withValues(alpha: 0.14)));
    }

    // ---- the line
    final start = c + Offset(_x(43.8), _y(34.3)) * s;
    final way = Path()
      ..moveTo(row.left + 15, row.center.dy)
      ..lineTo(row.right - 15, row.center.dy)
      ..cubicTo(row.right + 36, row.center.dy, row.right + 18, start.dy - 10, start.dx, start.dy);
    final la = LinePath(way).length;
    _logo(way, c, s);
    final written = LinePath(way);
    final lb = written.length - la, rowLength = row.width - 30;
    final ink = LineKit.stroke(10, line);
    void draw(LinePath p, double a, double b) {
      if (b > a) canvas.drawPath(p.cut(a, b), ink);
    }

    if (f < 1) {
      if (f1 < 1) return;
      final p = seg(f, 0.24, 1);
      draw(written, la * io(seg(p, 0.12, 1)), rowLength + (la + lb - rowLength) * io(seg(p, 0, 0.88)));
      return;
    }
    if (t <= 0) {
      final x = loop.value;
      if (x < 0.4) {
        draw(written, la + io(x / 0.4) * lb, la + lb);
      } else {
        draw(written, la, la + lb * io(seg(x, 0.4, 0.94)));
      }
      return;
    }

    // ---- right: the logo's line runs round and becomes the tick
    Offset at(double x, double y) => c + Offset(x - 195, y - 535) * s;
    final done = Path()..moveTo(start.dx, start.dy);
    _logo(done, c, s);
    final k = [at(292, 520), at(262, 458), at(205, 458), at(160, 458), at(122, 511), at(149, 538), at(181, 570), at(243, 503)];
    done
      ..cubicTo(k[0].dx, k[0].dy, k[1].dx, k[1].dy, k[2].dx, k[2].dy)
      ..cubicTo(k[3].dx, k[3].dy, k[4].dx, k[4].dy, k[5].dx, k[5].dy)
      ..lineTo(k[6].dx, k[6].dy)
      ..lineTo(k[7].dx, k[7].dy);
    final full = LinePath(done);
    final tick = (k[6] - k[5]).distance + (k[7] - k[6]).distance;
    final z = t - 1;
    if (z > 0) canvas.drawCircle(c, 112 * s * LineKit.out(seg(z, 0, 0.35)), Paint()..color = AppColors.fill);
    final p = seg(t, 0.12, 1.05);
    if (z < 0.4) draw(full, (full.length - tick) * io(seg(p, 0.12, 1)), lb + (full.length - lb) * io(seg(p, 0, 0.88)));
  }

  @override
  bool shouldRepaint(LoginStagePainter old) => true;
}

/// Runs [c] without an error when the page is closed in the middle.
Future<void> playQuiet(TickerFuture f) => f.orCancel.catchError((_) {});

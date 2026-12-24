import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// Pages that open through a shape (D-109): the tick of the code page, or the ring round a face. The page before sets the
/// shape and where it stands, then goes on; the next page's transition uses it up.
abstract final class PageReveal {
  static Offset? center;
  static double _scale = 1;
  static double _radius = 0;
  static bool _ring = false;

  /// The ring opens on the page below, which is already there.
  static bool leaving = false;

  static void tick(Offset at, double scale) {
    center = at;
    _scale = scale;
    _ring = false;
    leaving = false;
  }

  static void ring(Offset at, double radius, {bool leave = false}) {
    leaving = leave;
    center = at;
    _radius = radius;
    _ring = true;
  }

  static Duration get duration => Duration(milliseconds: _ring ? 750 : 2150);

  /// The new page seen through the growing shape.
  static Widget open(Animation<double> a, Widget child) => AnimatedBuilder(
        animation: a,
        child: PageBackdrop(child: child),
        builder: (context, child) {
          final at = center;
          if (a.isCompleted || at == null) return child!;
          return _ring
              ? CustomPaint(
                  foregroundPainter: _RingPainter(at, _radius, a.value),
                  child: ClipPath(clipper: _RingClip(at, _radius, a.value, hole: false), child: child),
                )
              : ClipPath(clipper: _TickClip(a.value * 2.15, at, _scale), child: child);
        },
      );

  /// The old page leaving with a growing round hole: the page under it is seen through the ring.
  static Widget leave(Animation<double> a, Widget child) => AnimatedBuilder(
        animation: a,
        child: child,
        builder: (context, child) {
          final at = center;
          if (at == null) return child!;
          final v = 1 - a.value;
          return CustomPaint(
              foregroundPainter: _RingPainter(at, _radius, v), child: ClipPath(clipper: _RingClip(at, _radius, v, hole: true), child: child));
        },
      );
}

double _ringRadius(Size size, Offset c, double r, double v) {
  final far = math.max(c.dx, size.width - c.dx), high = math.max(c.dy, size.height - c.dy);
  return LineKit.mix(r, math.sqrt(far * far + high * high) + 40, LineKit.io(v));
}

class _RingClip extends CustomClipper<Path> {
  _RingClip(this.c, this.r, this.v, {required this.hole});
  final Offset c;
  final double r, v;
  final bool hole;

  @override
  Path getClip(Size size) {
    final path = Path()..addOval(Rect.fromCircle(center: c, radius: _ringRadius(size, c, r, v)));
    if (hole) {
      path
        ..addRect(Offset.zero & size)
        ..fillType = PathFillType.evenOdd;
    }
    return path;
  }

  @override
  bool shouldReclip(_RingClip old) => old.v != v;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.c, this.r, this.v);
  final Offset c;
  final double r, v;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(c, _ringRadius(size, c, r, v), LineKit.stroke(LineKit.mix(15, 34, LineKit.io(v))));

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v;
}

class _TickClip extends CustomClipper<Path> {
  _TickClip(this.z, this.center, this.scale);
  final double z;
  final Offset center;
  final double scale;

  static Path _pill(Offset a, Offset b, double w) {
    final d = b - a;
    return Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(-w / 2, -w / 2, d.distance + w / 2, w / 2), Radius.circular(w / 2)));
  }

  @override
  Path getClip(Size size) {
    final g = LineKit.io(LineKit.seg(z, 1.25, 2.1));
    final w = LineKit.mix(10, 26, LineKit.pop(LineKit.seg(z, 0.1, 0.55))) + 34 * g;
    // Taller screens need a bigger tick to be fully open.
    final big = 16 * math.max(1.0, size.height / 844 / scale) * 1.6;
    final s = LineKit.mix(1.12, big, g * g) * scale;
    final h = LineKit.seg(g, 0, 0.5);
    final focus = Offset(LineKit.mix(196, 181, h), LineKit.mix(537, 568, h));
    Offset at(Offset p) => center + (p - focus) * s;
    const a = Offset(149, 538), b = Offset(181, 570), c = Offset(243, 503);
    final path = Path();
    for (final (p, q) in [(at(a), at(b)), (at(b), at(c))]) {
      final m = Matrix4.translationValues(p.dx, p.dy, 0)..rotateZ((q - p).direction);
      path.addPath(_pill(p, q, w * s), Offset.zero, matrix4: m.storage);
    }
    return path;
  }

  @override
  bool shouldReclip(_TickClip old) => old.z != z;
}

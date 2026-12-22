import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import 'logo_slider_painter.dart';

enum _Mode { hold, back, rip, fall, stars, done }

class _Bit {
  _Bit(math.Random r, double x, double y, double spread, this.color)
      : at = Offset(x + (r.nextDouble() - .5) * spread, y + (r.nextDouble() - .5) * 10),
        v = Offset((r.nextDouble() - .5) * 170, -50 - r.nextDouble() * 190),
        turn = r.nextDouble() * 6,
        spin = (r.nextDouble() - .5) * 12,
        size = Size(2 + r.nextDouble() * 5, 1.5 + r.nextDouble() * 3),
        life = .7 + r.nextDouble() * .7;
  Offset at;
  Offset v;
  double turn;
  final double spin;
  final Size size;
  double life;
  final Color color;
}

/// The movement of the token tear (board P18, D-106): a small clock-driven state that [TokenTearPainter] draws.
class TokenTear extends ChangeNotifier {
  TokenTear({required this.image, required this.size, required this.slider, required this.fromDark})
      : y = math.min(slider.bottom + 20, size.height - 60) {
    final r = math.Random(7);
    final n = (size.width / 2).ceil() + 2;
    for (var i = 0; i < n; i++) {
      final u = i * 2.0;
      _edge.add(math.sin(u * .21) * .7 + math.sin(u * .067 + 1) * .9 + (r.nextDouble() - .5) * 1.8);
      _fibreFar.add(4 + r.nextDouble() * 4.2 + math.sin(u * .13) * 1.6);
      _fibreNear.add(2.6 + r.nextDouble() * 3);
    }
  }

  final ui.Image image;
  final Size size;
  final Rect slider;
  final bool fromDark;

  /// Height of the perforation: just under the slider's row.
  final double y;

  final _edge = <double>[], _fibreFar = <double>[], _fibreNear = <double>[];
  final _r = math.Random();
  final bits = <_Bit>[];

  _Mode _mode = _Mode.hold;
  double _target = 0;

  /// 0–1: the paper has come loose from the screen.
  double lift = 0;

  /// 0–1: how far the tear has run, left to right.
  double torn = 0;

  /// 0–1: the halves on their way out.
  double fall = 0;
  double stars = 0;
  double time = 0;
  double _lastBit = 0;

  bool get done => _mode == _Mode.done;
  bool get ripped => stars > 0 || fall >= 1;
  bool get paperGone => fall >= 1;

  double get _forward => Motion.out.transform(fall.clamp(0.0, 1.0));
  double get newScale => ui.lerpDouble(1 - .07 * lift, 1, _forward)!;
  double get newCorner => 40 * lift * (1 - _forward);

  void drag(double progress) => _target = progress.clamp(0.0, 1.0);

  bool release() {
    if (_mode != _Mode.hold) return false;
    final go = _target >= .5;
    _mode = go ? _Mode.rip : _Mode.back;
    return go;
  }

  double edge(double u) => _edge[(u / 2).round().clamp(0, _edge.length - 1)];

  /// How far the lower half has dropped at [u].
  double gap(double u, double f) => u < f ? 118 * math.pow((f - u) / size.width, 1.35).toDouble() : 0;

  void _burst(int n, double x, double spread) {
    final colors = fromDark
        ? const [Color(0xFFE3F1E6), Color(0xFF8EB69B), Color(0xFF0B2B26)]
        : const [Color(0xFFFFFDF6), Color(0xFFE4DCC8), Color(0xFFF0EDE4)];
    for (var i = 0; i < n; i++) {
      bits.add(_Bit(_r, x, y + 4, spread, colors[i % colors.length]));
    }
  }

  void step(double dt) {
    time += dt;
    switch (_mode) {
      case _Mode.hold:
        lift = math.min(1, lift + dt * 4.5);
        torn += (_target - torn) * math.min(1, dt * 22);
      case _Mode.back:
        torn = math.max(0, torn - dt * 4);
        if (torn == 0) {
          lift = math.max(0, lift - dt * 5);
          if (lift == 0) _mode = _Mode.done;
        }
      case _Mode.rip:
        lift = 1;
        torn = math.min(1, torn + dt * 3.2);
        if (torn >= 1) {
          _mode = _Mode.fall;
          _burst(24, size.width / 2, size.width);
        }
      case _Mode.fall:
        fall = math.min(1, fall + dt / .92);
        if (fall >= 1) {
          _mode = _Mode.stars;
          stars = 1.8;
          bits.clear();
        }
      case _Mode.stars:
        stars -= dt;
        if (stars <= 0) _mode = _Mode.done;
      case _Mode.done:
    }
    if (torn - _lastBit > .035) {
      _burst(2, torn * size.width, 8);
      _lastBit = torn;
    }
    if (torn < _lastBit) _lastBit = torn;
    for (final b in bits) {
      b.v = Offset(b.v.dx * (1 - 1.5 * dt), b.v.dy + 560 * dt);
      b.at += b.v * dt;
      b.turn += b.spin * dt;
      b.life -= dt;
    }
    bits.removeWhere((b) => b.life <= 0);
    notifyListeners();
  }

  @override
  void dispose() {
    image.dispose();
    super.dispose();
  }
}

class TokenTearPainter extends CustomPainter {
  TokenTearPainter(this.t) : super(repaint: t);
  final TokenTear t;

  static const _holes = Color(0xFF00211D);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, y = t.y, f = t.torn * w * 1.04, k = t.lift;
    if (!t.paperGone) {
      // Shade over the new theme while the paper lies on it.
      final shade = (t.fromDark ? .24 : .40) * k * (1 - Motion.out.transform(t.fall));
      canvas.drawRect(Offset.zero & size, Paint()..color = _holes.withValues(alpha: shade));
      canvas.save();
      canvas
        ..translate(w / 2, y)
        ..scale(1 - .06 * k)
        ..translate(-w / 2, -y);
      final a = t.fall * 1.05, g = a * a;
      _half(canvas, () {
        // The lower half drops, swinging on its right end.
        canvas
          ..translate(w * .86 - g * 40, y + g * h * 1.02 + math.sin(a * 5) * 6 * math.min(1, a * 3))
          ..rotate(-(.10 * math.min(1, a * 2.2) + .34 * g))
          ..translate(-w * .86, -y);
        _lower(canvas, size, f);
      });
      _half(canvas, () {
        // The upper half flies up.
        final up = g * (1.2 - .2 * a);
        canvas
          ..translate(w * .5 + up * 34, y - up * h * .8)
          ..rotate(.055 * math.min(1, a * 2) + .16 * up - .012 * t.torn)
          ..translate(-w * .5, -y);
        _upper(canvas, size, f);
      });
      canvas.restore();
      for (final b in t.bits) {
        canvas
          ..save()
          ..translate(b.at.dx, b.at.dy)
          ..rotate(b.turn);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: b.size.width, height: b.size.height),
            Paint()..color = b.color.withValues(alpha: (b.life * 2.5).clamp(0.0, 1.0)));
        canvas.restore();
      }
    }
    _stars(canvas, size);
  }

  void _half(Canvas canvas, VoidCallback draw) {
    canvas.save();
    draw();
    canvas.restore();
  }

  /// The perforation: a half circle at each side and a row of small holes, clipped out of the paper.
  Path _punched(Rect area, double Function(double u) drop) {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(area);
    for (final u in [0.0, t.size.width]) {
      p.addOval(Rect.fromCircle(center: Offset(u, t.y + drop(u)), radius: 13 * t.lift));
    }
    for (var u = 24.0; u < t.size.width - 14; u += 13) {
      p.addOval(Rect.fromCircle(center: Offset(u, t.y + drop(u)), radius: 2.7 * t.lift));
    }
    return p;
  }

  void _shadow(Canvas canvas, Path path, double alpha, double blur, double dy) => canvas.drawPath(
      path.shift(Offset(0, dy)),
      Paint()
        ..color = Color.fromRGBO(0, 18, 15, alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));

  void _lower(Canvas canvas, Size size, double f) {
    final w = size.width, h = size.height, y = t.y;
    final outline = Path()..moveTo(6, h - 8);
    for (var u = 6.0; u <= w - 6; u += 12) {
      outline.lineTo(u, y + 6 + t.gap(u, f));
    }
    outline
      ..lineTo(w - 6, h - 8)
      ..close();
    if (t.lift > 0) _shadow(canvas, outline, .45 * t.lift, 12, 9);

    // The picture bent along the tear: a strip of triangles, its top edge the torn paper.
    const step = 5.0;
    final at = <Offset>[], tex = <Offset>[], idx = <int>[];
    for (var u = 0.0;; u = math.min(u + step, w)) {
      final e = t.lift > 0 ? t.edge(u) : 0.0, d = t.gap(u, f);
      at
        ..add(Offset(u, y + e + d))
        ..add(Offset(u, h + d));
      tex
        ..add(Offset(u, y + e))
        ..add(Offset(u, h));
      if (u >= w) break;
    }
    for (var i = 0; i + 3 < at.length; i += 2) {
      idx.addAll([i, i + 1, i + 2, i + 1, i + 3, i + 2]);
    }
    final sx = w / t.image.width, sy = h / t.image.height;
    canvas.save();
    canvas.clipPath(_punched(Rect.fromLTRB(-40, y - 60, w + 40, h + 200), (u) => t.gap(u, f)));
    canvas.drawVertices(
      ui.Vertices(ui.VertexMode.triangles, at, textureCoordinates: tex, indices: idx),
      BlendMode.srcOver,
      Paint()
        ..shader = ui.ImageShader(
            t.image, TileMode.clamp, TileMode.clamp, Matrix4.diagonal3Values(sx, sy, 1).storage,
            filterQuality: FilterQuality.medium),
    );
    if (f > 2) {
      // Light and shade on the curl.
      final curl = Path()..moveTo(0, h + t.gap(0, f));
      for (var u = 0.0; u <= w; u += 8) {
        curl.lineTo(u, y + t.edge(u) + t.gap(u, f));
      }
      curl
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        curl,
        Paint()
          ..shader = ui.Gradient.linear(Offset(f - 230, 0), Offset(f + 50, 0), [
            const Color(0x00000000),
            Color.fromRGBO(255, 255, 255, .10 * (1 - t.fall)),
            Color.fromRGBO(0, 20, 16, .13 * (1 - t.fall)),
            const Color(0x00000000),
          ], const [0, .45, .8, 1]),
      );
    }
    canvas.restore();
    _fibres(canvas, f, 1);
  }

  void _upper(Canvas canvas, Size size, double f) {
    final w = size.width, y = t.y, k = t.lift;
    if (k > 0) _shadow(canvas, Path()..addRRect(RRect.fromLTRBR(6, 6, w - 6, y - 2, const Radius.circular(30))), .42 * k, 11, 8);
    final piece = Path()
      ..moveTo(0, y + t.edge(0))
      ..lineTo(0, 30 * k)
      ..quadraticBezierTo(0, 0, 30 * k, 0)
      ..lineTo(w - 30 * k, 0)
      ..quadraticBezierTo(w, 0, w, 30 * k)
      ..lineTo(w, y + t.edge(w));
    for (var u = w; u >= 0; u -= 4) {
      piece.lineTo(u, y + (k > 0 ? t.edge(u) : 0));
    }
    piece.close();
    canvas
      ..save()
      ..clipPath(piece)
      ..clipPath(_punched(Rect.fromLTRB(-40, -40, w + 40, y + 40), (_) => 0))
      ..drawImageRect(t.image, Offset.zero & Size(t.image.width.toDouble(), t.image.height.toDouble()), Offset.zero & size,
          Paint()..filterQuality = FilterQuality.medium);
    // The picture holds a still slider; the moving one is drawn over it.
    paintLogoSlider(canvas, t.slider, t.fromDark ? 1 - t.torn : t.torn);
    canvas.restore();
    if (f > 2) _fibres(canvas, f, -1);
  }

  /// Rough paper fibres along the part that is torn. [side]: 1 = lower half, -1 = upper half.
  void _fibres(Canvas canvas, double f, int side) {
    final w = t.size.width, end = math.min(f, w);
    final colors = t.fromDark ? const [Color(0xFF8EB69B), Color(0xFFE3F1E6)] : const [Color(0xFFE4DCC8), Color(0xFFFFFDF6)];
    for (final (lengths, color) in [(t._fibreFar, colors[0]), (t._fibreNear, colors[1])]) {
      final top = <Offset>[], tips = <Offset>[];
      for (var u = 13.0; u <= end - (end < w ? 0 : 13); u += 3) {
        final n = lengths[(u ~/ 2).clamp(0, lengths.length - 1)] * ((f - u) / 14 + .15).clamp(0.0, 1.0);
        final v = t.y + t.edge(u) + (side > 0 ? t.gap(u, f) : 0);
        top.add(Offset(u, v + side * 1.2));
        tips.add(Offset(u, v - side * n));
      }
      if (top.length < 2) continue;
      canvas.drawPath(Path()..addPolygon([...top, ...tips.reversed], true), Paint()..color = color);
    }
  }

  static const _spots = [
    (.10, .04, 6.0), (.29, .055, 4.0), (.45, .03, 5.0), (.60, .065, 7.0), (.77, .035, 4.5), (.90, .08, 6.0), //
    (.85, .25, 4.0), (.06, .28, 5.0), (.95, .56, 5.0), (.04, .62, 4.0), (.54, .85, 5.0), (.87, .84, 6.0), (.13, .83, 4.0),
  ];

  /// A few small stars once the new theme is in place.
  void _stars(Canvas canvas, Size size) {
    if (t.stars <= 0) return;
    for (final (i, s) in _spots.indexed) {
      final a = ((1.8 - t.stars) * 4 - i * .16).clamp(0.0, 1.0) * (t.stars * 1.4).clamp(0.0, 1.0);
      if (a <= 0) continue;
      final r = s.$3 * (.75 + .25 * math.sin(t.time * 6 + i * 2)) * (1.6 - .6 * a);
      final c = Offset(s.$1 * size.width, s.$2 * size.height);
      canvas.drawPath(
        Path()
          ..addPolygon([
            for (var j = 0; j < 8; j++) c + Offset.fromDirection(j * math.pi / 4, j.isOdd ? r * .26 : r),
          ], true),
        Paint()
          // The new theme is light when the old one was dark: warm stars on it, mint stars on dark.
          ..color = (t.fromDark ? (s.$2 < .23 ? const Color(0xFFFFE9A8) : const Color(0xFFE9B23F)) : const Color(0xFFDAF1DE))
              .withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(TokenTearPainter old) => old.t != t;
}

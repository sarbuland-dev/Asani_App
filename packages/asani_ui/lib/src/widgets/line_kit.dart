import 'dart:math' as math;
import 'dart:ui' show PathMetric, Tangent;

import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// Tools for the drawn line of the patient app (D-109): one thick round line that draws itself, bends round corners and
/// becomes the queue, the visit, the family, the booking steps. Forest on light, mint on dark.
abstract final class LineKit {
  static Color get color => AppColors.accent;

  /// Starts a page's own opening. The patient app sets it: a page that a line is running to waits until the line is there.
  static void Function(BuildContext context, VoidCallback start) whenOpen = (_, start) => start();

  static Paint stroke(double width, [Color? c]) => Paint()
    ..color = c ?? color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Where [t] stands between [a] and [b], 0..1.
  static double seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double mix(double a, double b, double p) => a + (b - a) * p;
  static double io(double p) => p < 0.5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;
  static double out(double p) => 1 - math.pow(1 - p, 3).toDouble();

  /// Grows a little past its size and settles.
  static double pop(double p) => p <= 0 ? 0 : (p >= 1 ? 1 : out(p) * (1 + 0.16 * math.sin(p * math.pi)));

  /// Straight pieces through [p] with corners of radius [r].
  static Path rounded(List<Offset> p, double r) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (var i = 1; i < p.length - 1; i++) {
      final a = p[i - 1], b = p[i], c = p[i + 1];
      final u = (a - b).distance, v = (c - b).distance;
      if (u == 0 || v == 0) continue;
      final q = math.min(r, math.min(u / 2, v / 2));
      final from = b + (a - b) * (q / u), to = b + (c - b) * (q / v);
      path
        ..lineTo(from.dx, from.dy)
        ..quadraticBezierTo(b.dx, b.dy, to.dx, to.dy);
    }
    return path..lineTo(p.last.dx, p.last.dy);
  }

  /// Text centred on [at] (or starting / ending there with [align]); [at] is the vertical middle.
  static void text(Canvas canvas, String s, Offset at, TextStyle style, {TextAlign align = TextAlign.center, double maxWidth = 400}) {
    final p = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…')
      ..layout(maxWidth: maxWidth);
    final dx = switch (align) { TextAlign.center => p.width / 2, TextAlign.end || TextAlign.right => p.width, _ => 0.0 };
    p.paint(canvas, at - Offset(dx, p.height / 2));
    p.dispose();
  }

  static final _svg = <String, Path>{};

  /// The same path strings as the design board (M L H V C S Q A Z, big and small letters). Parsed once per string.
  static Path svg(String d) => _svg.putIfAbsent(d, () => _parse(d));

  static Path _parse(String d) {
    final path = Path();
    final tokens = RegExp(r'[MLHVCSQAZmlhvcsqaz]|-?(?:\d*\.\d+|\d+\.?)(?:e-?\d+)?').allMatches(d).map((m) => m[0]!).toList();
    var i = 0, x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, cx = 0.0, cy = 0.0;
    var cmd = 'M', before = '';
    double n() => double.parse(tokens[i++]);
    while (i < tokens.length) {
      if (RegExp('[A-Za-z]').hasMatch(tokens[i][0])) cmd = tokens[i++];
      final up = cmd.toUpperCase(), rel = cmd != up;
      final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
      switch (up) {
        case 'M':
          x = ox + n();
          y = oy + n();
          sx = x;
          sy = y;
          path.moveTo(x, y);
          cmd = rel ? 'l' : 'L';
        case 'L':
          x = ox + n();
          y = oy + n();
          path.lineTo(x, y);
        case 'H':
          x = ox + n();
          path.lineTo(x, y);
        case 'V':
          y = oy + n();
          path.lineTo(x, y);
        case 'C' || 'S':
          final smooth = up == 'S';
          final keep = before == 'C' || before == 'S';
          final x1 = smooth ? (keep ? 2 * x - cx : x) : ox + n(), y1 = smooth ? (keep ? 2 * y - cy : y) : oy + n();
          cx = ox + n();
          cy = oy + n();
          x = ox + n();
          y = oy + n();
          path.cubicTo(x1, y1, cx, cy, x, y);
        case 'Q':
          final x1 = ox + n(), y1 = oy + n();
          x = ox + n();
          y = oy + n();
          path.quadraticBezierTo(x1, y1, x, y);
        case 'A':
          final rx = n(), ry = n(), rot = n();
          final large = n() != 0, sweep = n() != 0;
          x = ox + n();
          y = oy + n();
          path.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: large, clockwise: sweep);
        case 'Z':
          path.close();
          x = sx;
          y = sy;
      }
      before = up;
    }
    return path;
  }
}

/// A path measured once, so every frame only cuts out the piece to draw.
class LinePath {
  LinePath(this.path) : _m = path.computeMetrics().toList() {
    length = _m.fold(0, (s, m) => s + m.length);
  }
  factory LinePath.svg(String d) => _svg.putIfAbsent(d, () => LinePath(LineKit.svg(d)));
  static final _svg = <String, LinePath>{};

  final Path path;
  final List<PathMetric> _m;
  late final double length;

  /// The piece between [from] and [to], in pixels along the line.
  Path cut(double from, double to) {
    final out = Path();
    var at = 0.0;
    for (final m in _m) {
      final a = (from - at).clamp(0.0, m.length), b = (to - at).clamp(0.0, m.length);
      if (b > a) out.addPath(m.extractPath(a, b), Offset.zero);
      at += m.length;
    }
    return out;
  }

  Tangent? tangent(double d) {
    var at = 0.0;
    for (final m in _m) {
      if (d <= at + m.length || m == _m.last) return m.getTangentForOffset((d - at).clamp(0.0, m.length));
      at += m.length;
    }
    return null;
  }

  Offset at(double d) => tangent(d)?.position ?? Offset.zero;

  /// Draws the first [p] (0..1) of the line, or the piece [from]..[p].
  void draw(Canvas canvas, Paint paint, double p, [double from = 0]) {
    if (p > from) canvas.drawPath(p >= 1 && from <= 0 ? path : cut(from * length, p * length), paint);
  }

  /// Dots or dashes: [on] pixels drawn, [off] left out.
  void dashed(Canvas canvas, Paint paint, double on, double off, {double shift = 0, double p = 1}) {
    for (var d = -(shift % (on + off)); d < length * p; d += on + off) {
      final a = math.max(0.0, d), b = math.min(length * p, d + on);
      if (b > a) canvas.drawPath(cut(a, b), paint);
    }
  }
}

/// Plays a story once when the page opens and then stands still at its end: [builder] gets the seconds since the start.
/// With the phone's "Remove animations" on the end shows at once. [loop] keeps the clock running after the story
/// (small pulses).
class LineStory extends StatefulWidget {
  const LineStory({super.key, required this.seconds, required this.builder, this.loop = false, this.child});
  final double seconds;
  final bool loop;
  final Widget? child;
  final Widget Function(BuildContext context, double t, Widget? child) builder;

  @override
  State<LineStory> createState() => _LineStoryState();
}

class _LineStoryState extends State<LineStory> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this);
  bool _on = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.stop();
      _c.value = widget.seconds;
      _on = true;
    } else if (!_on) {
      _on = true;
      final end = widget.loop ? 36000.0 : widget.seconds;
      LineKit.whenOpen(context, () {
        if (mounted) _c.animateTo(end, duration: Duration(milliseconds: (end * 1000).round()), curve: Curves.linear);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _c, child: widget.child, builder: (context, child) => widget.builder(context, _c.value, child));
}

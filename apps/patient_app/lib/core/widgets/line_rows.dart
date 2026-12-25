import 'dart:async';
import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import '../router/line_page.dart';

/// The circle of one row on the line.
enum LineNode { open, done, clock, step1, step2, step3 }

class LineRow {
  const LineRow(this.child, {this.node, this.onCircle});
  final Widget child;

  /// Null: a row without a circle (a small heading).
  final LineNode? node;

  /// A tap on the circle (48 x 48). Not announced: the row itself is the control for screen readers.
  final VoidCallback? onCircle;
}

/// Rows hanging on one line down the left side (boards P17 and P17b): the fields of a form, the visits of a person. When
/// the page opens the line snakes over the rows and leaves them behind as it straightens. Then it stands at [reached];
/// the rest of the way is an empty tube.
class LineRows extends StatefulWidget {
  const LineRows({super.key, required this.rows, required this.reached, this.fromRing = false, this.gap = 14, this.wait = 0, this.run, this.bead = true});
  final List<LineRow> rows;

  /// The line is solid down to the circle of this row; rows.length = to the very bottom.
  final int reached;

  /// The line comes from a ring in the middle above, not from the header on the left.
  final bool fromRing;
  final double gap;

  /// Seconds before the line starts.
  final double wait;

  /// 0..1: the line leaves the form and runs off the bottom (on to the photo step).
  final Animation<double>? run;
  final bool bead;

  static const x = 44.0;

  /// Room above the rows for a line that comes from a ring.
  static const lead = 34.0;

  @override
  State<LineRows> createState() => _LineRowsState();
}

class _LineRowsState extends State<LineRows> with TickerProviderStateMixin {
  static const _story = 2.5;
  late final _open = AnimationController(vsync: this, duration: Duration(milliseconds: ((_story + widget.wait) * 1000).round()));
  late final _step = AnimationController(vsync: this, duration: const Duration(milliseconds: 400), value: 1);
  late final _ticks = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  late final _bead = AnimationController(vsync: this, duration: const Duration(seconds: 5));
  var _keys = <GlobalKey>[];
  late int _from = widget.reached;
  late List<LineNode?> _old = _nodes;
  bool _on = false;

  List<LineNode?> get _nodes => [for (final r in widget.rows) r.node];

  /// Seconds of the opening.
  double get _t => _open.value * (_story + widget.wait) - widget.wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _open.value = 1;
      _bead.stop();
    } else if (!_on) {
      LineKit.whenOpen(context, () {
        if (!mounted) return;
        unawaited(_open.forward().orCancel.then((_) {
          if (mounted && widget.bead) _bead.repeat();
        }).catchError((_) {}));
      });
    }
    _on = true;
  }

  @override
  void didUpdateWidget(LineRows old) {
    super.didUpdateWidget(old);
    final still = Motion.reduced(context);
    if (old.reached != widget.reached) {
      _from = old.reached;
      still ? _step.value = 1 : unawaited(_step.forward(from: 0).orCancel.catchError((_) {}));
    }
    final before = [for (final r in old.rows) r.node];
    if (before.length == widget.rows.length && !_same(before, _nodes)) {
      _old = before;
      still ? _ticks.value = 1 : unawaited(_ticks.forward(from: 0).orCancel.catchError((_) {}));
    } else if (before.length != widget.rows.length) {
      _old = _nodes;
      _from = widget.reached;
    }
  }

  static bool _same(List<LineNode?> a, List<LineNode?> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    for (final c in [_open, _step, _ticks, _bead]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.rows.length) {
      _keys.add(GlobalKey());
    }
    _keys = _keys.sublist(0, widget.rows.length);
    final rows = LayoutBuilder(
      builder: (context, box) => CustomPaint(
        painter: _RowsPainter(this),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.minHeight),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: widget.fromRing ? LineRows.lead : 24),
            for (final (i, r) in widget.rows.indexed)
              ClipRect(
                key: _keys[i],
                clipper: _open.isCompleted ? null : _RowClip(this, i),
                child: Stack(children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(76, widget.gap / 2, 24, widget.gap / 2),
                    child: SizedBox(width: double.infinity, child: r.child),
                  ),
                  if (r.onCircle != null)
                    Positioned(
                      left: LineRows.x - 24,
                      width: 48,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: r.onCircle,
                          child: const SizedBox.square(dimension: 48),
                        ),
                      ),
                    ),
                ]),
              ),
            SizedBox(height: widget.gap),
          ]),
        ),
      ),
    );
    return widget.fromRing ? rows : LineEnd(shape: LineShape.point, at: const Offset(LineRows.x, 0), way: const [352, 420, 44], child: rows);
  }
}

/// How far right the snake reaches: the first two rows let go before the others.
double _reach(double t, int row, double right) {
  final a = row < 2 ? 1.1 : 1.24;
  return LineKit.mix(right, LineRows.x, LineKit.io(LineKit.seg(t, a, a + 0.65)));
}

class _RowClip extends CustomClipper<Rect> {
  _RowClip(this.s, this.row) : super(reclip: s._open);
  final _LineRowsState s;
  final int row;

  @override
  Rect getClip(Size size) {
    if (s._t <= 0) return Rect.zero;
    final x = _reach(s._t, row, size.width - LineRows.x);
    // Finished: room for shadows and focus rings.
    return x <= LineRows.x + 0.5 ? (Offset.zero & size).inflate(20) : Rect.fromLTRB(x + 7, 0, size.width, size.height);
  }

  @override
  bool shouldReclip(_RowClip old) => true;
}

class _RowsPainter extends CustomPainter {
  _RowsPainter(this.s) : super(repaint: Listenable.merge([s._open, s._step, s._ticks, s._bead, s.widget.run]));
  final _LineRowsState s;

  @override
  void paint(Canvas canvas, Size size) {
    final base = s.context.findRenderObject();
    if (base == null || s._keys.isEmpty) return;
    const x = LineRows.x;
    final w = s.widget, t = s._t;
    final ys = [
      for (final k in s._keys)
        if (k.currentContext?.findRenderObject() case final RenderBox b) b.localToGlobal(Offset(0, b.size.height / 2), ancestor: base).dy else 0.0,
    ];
    final empty = AppColors.dark ? AppColors.borderStrong : AppColors.border, page = AppColors.notch;
    final top = Offset(w.fromRing ? size.width / 2 : x, w.fromRing ? -24 : -8);
    final leadIn = [top, if (w.fromRing) ...[Offset(size.width / 2, 2), const Offset(x, 2)]];

    // ---- the empty tube shows once the line has straightened
    final tube = LineKit.seg(t, 1.6, 1.9);
    if (tube > 0) {
      final way = Path()
        ..moveTo(x, w.fromRing ? 30 : -8)
        ..lineTo(x, size.height + 10);
      canvas.drawPath(way, LineKit.stroke(16, empty.withValues(alpha: tube)));
      canvas.drawPath(way, LineKit.stroke(11, page.withValues(alpha: page.a * tube)));
    }

    // ---- the line
    double stop(int i) => i >= ys.length ? size.height + 10 : ys[i];
    final ink = LineKit.stroke(15);
    final target = LineKit.mix(stop(s._from), stop(w.reached), LineKit.io(s._step.value));
    final run = LineKit.io(w.run?.value ?? 0);
    final end = LineKit.mix(target, size.height + 60, run);
    if (t < 2.45) {
      if (t <= 0) return;
      // Only what a phone shows takes part in the snake.
      final n = math.min(ys.length, 5);
      final p = [...leadIn];
      for (var i = 0; i + 1 < n; i += 2) {
        final r = _reach(t, i, size.width - x);
        p.addAll([Offset(x, ys[i]), Offset(r, ys[i]), Offset(r, ys[i + 1]), Offset(x, ys[i + 1])]);
      }
      p.add(Offset(x, math.max(ys[n - 1], p.last.dy + 1)));
      final path = LinePath(LineKit.rounded(p, 28));
      final straight = LinePath(LineKit.rounded([...leadIn, Offset(x, target)], 14)).length;
      final back = LineKit.io(LineKit.seg(t, 1.85, 2.45));
      path.draw(canvas, ink, back > 0 ? (LineKit.mix(path.length, straight, back) / path.length).clamp(0, 1) : LineKit.io(LineKit.seg(t, 0, 1.15)));
    } else {
      final path = LinePath(LineKit.rounded([...leadIn, Offset(x, end)], 14));
      canvas.drawPath(path.path, ink);
      final z = s._bead.value * 5 * 260;
      if (s._bead.isAnimating && run == 0 && z > 6 && z < path.length - 32) {
        canvas.drawPath(path.cut(z, z + 26), LineKit.stroke(4, AppColors.onFill));
      }
    }

    // ---- the circles
    for (final (i, r) in w.rows.indexed) {
      final node = r.node;
      if (node == null) continue;
      final z = LineKit.pop(LineKit.seg(t, 1.6 + math.min(i, 6) * 0.07, 1.95 + math.min(i, 6) * 0.07));
      if (z <= 0) continue;
      final changed = i < s._old.length && s._old[i] != node, c = changed ? s._ticks.value : 1.0;
      canvas.save();
      canvas.translate(x, ys[i]);
      canvas.scale(z * (changed ? 1 + 0.2 * math.sin(c * math.pi) : 1));
      final on = end >= ys[i] - 14;
      switch (node) {
        case LineNode.clock:
          canvas.drawCircle(Offset.zero, 17, Paint()..color = page.a == 0 ? AppColors.background : page);
          canvas.drawCircle(Offset.zero, 14, Paint()..color = AppColors.lime);
          canvas.drawPath(LineKit.svg('M0 -7V0L5 3.5'), LineKit.stroke(2.6, AppColors.onLime));
        case LineNode.done:
          canvas.drawCircle(Offset.zero, 16, Paint()..color = AppColors.fill);
          LinePath.svg('M-5.5 0l4 4.5l7.2 -8.2').draw(canvas, LineKit.stroke(3.6, AppColors.onFill), c);
        case _:
          canvas.drawCircle(Offset.zero, 13, Paint()..color = page);
          canvas.drawCircle(Offset.zero, 13, LineKit.stroke(6, on ? AppColors.accent : empty));
          final step = node.index - LineNode.step1.index;
          if (step >= 0) {
            LineKit.text(canvas, '${step + 1}', Offset.zero,
                AppText.labelMedium.copyWith(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w800, color: on ? AppColors.accent : AppColors.textSecondary));
          }
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RowsPainter old) => true;
}

import 'dart:async';
import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// One circle on the queue line. [slot] 0 is the doctor, 1 is next, and so on.
class QueueSpot {
  const QueueSpot(this.id, this.label, this.slot, {this.mine = false, this.more = false});
  final String id;
  final String label;
  final double slot;
  final bool mine;

  /// The "+8" circle: people between the next few and you who do not fit on the line.
  final bool more;
}

/// Works out who stands where on the line (board P5, P8; D-109).
///
/// [slots] is how many places fit behind the doctor. When more people are ahead of you than fit, the first ones show,
/// then one "+n" circle, then you: you are always on the screen.
List<QueueSpot> queueSpots({
  required String prefix,
  required int mine,
  required int serving,
  required List<int> active,
  required bool passed,
  required bool nextUp,
  required int slots,
}) {
  final waiting = (active.where((n) => n != mine && n != serving).toSet().toList()..sort());
  final ahead = passed || nextUp || serving == mine ? const <int>[] : waiting.where((n) => n < mine).toList();
  final behind = passed || nextUp || serving == mine ? waiting : waiting.where((n) => n > mine).toList();
  QueueSpot of(int n, int slot) => QueueSpot('$n', '$prefix-$n', slot.toDouble(), mine: n == mine);

  final out = <QueueSpot>[if (serving > 0) of(serving, 0)];
  var slot = 1;
  final room = math.max(3, slots - 1); // one place stays free behind you
  if (ahead.length + 1 > room) {
    final first = ahead.take(room - 2).toList();
    for (final n in first) {
      out.add(of(n, slot++));
    }
    out.add(QueueSpot('more', '+${ahead.length - first.length}', (slot++).toDouble(), more: true));
  } else {
    for (final n in ahead) {
      out.add(of(n, slot++));
    }
  }
  // Skipped: the place right after the doctor's patient stays free for you.
  if (passed) {
    slot++;
  } else if (serving != mine) {
    out.add(of(mine, slot++));
  }
  for (final n in behind) {
    if (slot > slots) break;
    out.add(of(n, slot++));
  }
  return out;
}

/// The live queue as a line (board P5 / P8): it leaves the green header at the left, runs down past the cards and turns
/// through the open space. Every circle is a token; you are the filled one. When the queue moves, everyone slides along
/// the line. [child] is the page content; its last [queueHeight] pixels stay free for the queue.
class QueueLine extends StatefulWidget {
  const QueueLine({
    super.key,
    required this.child,
    required this.prefix,
    required this.mine,
    required this.serving,
    required this.active,
    this.passed = false,
    this.nextUp = false,
  });
  final Widget child;
  final String prefix;
  final int mine;
  final int serving;
  final List<int> active;
  final bool passed;
  final bool nextUp;

  static const queueHeight = 196.0;

  @override
  State<QueueLine> createState() => _QueueLineState();
}

class _QueueLineState extends State<QueueLine> with TickerProviderStateMixin {
  /// Draws the line on opening, 1.6 s.
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  /// Moves the circles to their new places, 0.6 s.
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 600), value: 1);

  /// The side road through reception: 0 = on the main line, 1 = passed and waiting on the side road.
  late final _side = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  /// Coming back from reception into the kept place, 0..1.
  late final _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  /// Endless clock for the pulse and the bead.
  late final _clock = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  Map<String, double> _from = {};
  Map<String, QueueSpot> _now = {};
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _draw.value = 1;
      _clock.stop();
    } else {
      if (!_started) {
        LineKit.whenOpen(context, () {
          if (mounted) unawaited(_draw.forward().orCancel.catchError((_) {}));
        });
      }
      if (!_clock.isAnimating) unawaited(_clock.repeat().orCancel.catchError((_) {}));
    }
    // Opened late: the state is shown as it is now, the move is not played again.
    if (!_started) _side.value = widget.passed ? 1 : 0;
    _started = true;
  }

  @override
  void didUpdateWidget(QueueLine old) {
    super.didUpdateWidget(old);
    final still = Motion.reduced(context);
    if (widget.passed && !old.passed) {
      _back.value = 0;
      still ? _side.value = 1 : unawaited(_side.forward(from: 0).orCancel.catchError((_) {}));
    } else if (!widget.passed && old.passed) {
      if (still || !widget.nextUp) {
        _side.value = 0;
        _back.value = 0;
      } else {
        unawaited(_back.forward(from: 0).orCancel.then((_) {
          if (!mounted) return;
          _side.value = 0;
          _back.value = 0;
        }).catchError((_) {}));
      }
    }
  }

  /// Notes who has to move where. Called while building, so the painter always has the newest places.
  void _place(List<QueueSpot> spots) {
    final next = {for (final s in spots) s.id: s};
    final same = next.length == _now.length && next.entries.every((e) => _now[e.key]?.slot == e.value.slot && _now[e.key]?.label == e.value.label);
    if (same) return;
    final first = _now.isEmpty;
    final p = Curves.easeInOutCubic.transform(_move.value);
    final at = {for (final s in _now.values) s.id: LineKit.mix(_from[s.id] ?? s.slot, s.slot, p)};
    // Who left goes on through the doctor's end; who is new comes in from behind.
    _from = {
      for (final s in next.values) s.id: at[s.id] ?? (first ? s.slot : s.slot + 1.0),
      for (final e in at.entries)
        if (!next.containsKey(e.key)) e.key: e.value,
    };
    _gone = {for (final s in _now.values) if (!next.containsKey(s.id) && !s.more) s.id: s};
    _now = next;
    if (first || Motion.reduced(context)) {
      _move.value = 1;
      _gone = {};
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_move.forward(from: 0).orCancel.catchError((_) {}));
      });
      _move.value = 0;
    }
  }

  Map<String, QueueSpot> _gone = {};

  @override
  void dispose() {
    for (final c in [_draw, _move, _side, _back, _clock]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final geo = _QueueWay(box.maxWidth);
        _place(queueSpots(
          prefix: widget.prefix,
          mine: widget.mine,
          serving: widget.serving,
          active: widget.active,
          passed: widget.passed,
          nextUp: widget.nextUp,
          slots: geo.slots,
        ));
        return CustomPaint(
          painter: _QueuePainter(
            repaint: Listenable.merge([_draw, _move, _side, _back, _clock]),
            geo: geo,
            state: this,
            dark: AppColors.dark,
            mineLabel: '${widget.prefix}-${widget.mine}',
          ),
          child: widget.child,
        );
      });
}

/// The way of the line for a page [w] wide: only the queue part, measured from the point where it turns right.
class _QueueWay {
  factory _QueueWay(double w) => _cache.putIfAbsent(w, () => _QueueWay._(w));
  _QueueWay._(this.w) {
    final right = w - 90;
    row = LinePath(LineKit.svg('M14 -26Q14 0 40 0H${right}A46 46 0 0 1 $right 92H-20'));
    start = LinePath(LineKit.svg('M14 -26Q14 0 40 0H62')).length;
    slots = math.max(3, ((row.length - 30 - start - 94) / 66).floor() + 1);
  }
  static final _cache = <double, _QueueWay>{};
  final double w;
  late final LinePath row;
  late final double start;
  late final int slots;

  double along(double slot) => start + (slot <= 0 ? 0 : (slot <= 1 ? 94 * slot : 94 + (slot - 1) * 66));

  static final side = LinePath(LineKit.svg('M62 0V60Q62 92 94 92H124Q156 92 156 60V0'));
}

class _QueuePainter extends CustomPainter {
  _QueuePainter({required Listenable repaint, required this.geo, required this.state, required this.dark, required this.mineLabel})
      : super(repaint: repaint);
  final _QueueWay geo;
  final _QueueLineState state;
  final bool dark;
  final String mineLabel;

  static const _amber = Color(0xFFF3C98B), _amberEdge = Color(0xFFD08A2E), _onAmber = Color(0xFF4A2E00);

  @override
  void paint(Canvas canvas, Size size) {
    final page = dark ? AppColors.background : AppColors.surface;
    final line = LineKit.color;
    final top = size.height - QueueLine.queueHeight + 48; // the middle of the first row
    final clock = state._clock.value * 60;
    final io = LineKit.io, seg = LineKit.seg;

    // How far the drawing is: first down the side, then along the queue.
    final drawn = io(state._draw.value);
    final down = top - 26 + 40; // starts 40 px up, under the header
    final whole = down + geo.row.length;
    final side = state._side.value, back = state._back.value;
    final onSide = side > 0 || back > 0;
    // The end of the line pulls back to make room for the side road.
    final room = io(seg(side, 0, 0.8)) * (1 - io(seg(back, 0.75, 1)));
    final len = whole * drawn - (geo.row.length - geo.start - 455).clamp(0.0, 400.0) * room;
    final wide = LineKit.stroke(15, line);
    if (len > 0) canvas.drawLine(Offset(14, -40), Offset(14, -40 + math.min(down, len)), wide);

    canvas.save();
    canvas.translate(0, top);
    final rowLen = len - down;

    if (onSide) {
      final show = seg(side, 0, 0.4) * (1 - seg(back, 0.8, 1));
      final edge = LineKit.stroke(16, AppColors.border.withValues(alpha: show)), inner = LineKit.stroke(11, page.withValues(alpha: show));
      canvas.drawPath(_QueueWay.side.path, edge);
      canvas.drawPath(_QueueWay.side.path, inner);
      final f = back > 0 ? LineKit.mix(0.24, 1, io(seg(back, 0.05, 0.8))) : 0.24 * io(seg(side, 0, 0.95));
      if (f > 0.01 && show > 0) _QueueWay.side.draw(canvas, LineKit.stroke(15, line.withValues(alpha: show)), f);
      final z = LineKit.pop(show);
      if (z > 0) {
        canvas.save();
        canvas.translate(109, 92);
        canvas.scale(z);
        canvas.drawCircle(Offset.zero, 22, Paint()..color = page);
        canvas.drawCircle(Offset.zero, 22, LineKit.stroke(5, back > 0.35 ? line : AppColors.borderStrong));
        canvas.drawPath(LineKit.svg('M-10 7H10M-8 7V0H8V7M-4 0a4 4 0 0 1 8 0M0 -7V-10'), LineKit.stroke(2.3, line));
        canvas.restore();
      }
    }

    if (rowLen > 0) {
      canvas.drawPath(geo.row.cut(0, rowLen), wide);
      // A small light bead runs along the line now and then.
      if (state._draw.isCompleted && state._clock.isAnimating) {
        final d = rowLen - (clock * 85) % (rowLen + 500);
        if (d > 0 && d < rowLen - 24) canvas.drawPath(geo.row.cut(d, d + 20), LineKit.stroke(3.5, page));
      }
    }

    // The doctor's end: a ring that breathes out.
    final head = seg(rowLen, 0, geo.start);
    if (head > 0) {
      canvas.drawCircle(const Offset(62, 0), 32, LineKit.stroke(6, line.withValues(alpha: head)));
      final h = (clock / 2.2) % 1;
      if (state._clock.isAnimating) canvas.drawCircle(const Offset(62, 0), 32 + 12 * h, LineKit.stroke(2.5, line.withValues(alpha: 0.6 * (1 - h) * head)));
      final sub = AppColors.textSecondary;
      canvas.drawPath(LineKit.svg('M100 -38Q88 -38 83 -30'), LineKit.stroke(1.6, sub.withValues(alpha: head)));
      LineKit.text(canvas, 'With doctor', const Offset(104, -38), AppText.labelSmall.copyWith(color: sub.withValues(alpha: head), fontWeight: FontWeight.w600),
          align: TextAlign.start);
      if (state.widget.serving <= 0) {
        canvas.drawCircle(const Offset(62, 0), 21, Paint()..color = page);
        LineKit.text(canvas, '—', const Offset(62, 0), AppText.labelMedium.copyWith(color: sub));
      }
    }

    // Everybody on the line.
    final p = Curves.easeInOutCubic.transform(state._move.value);
    void spot(QueueSpot s, double slot, double alpha) {
      final along = geo.along(slot);
      final at = geo.row.at(along) + (slot < 0 ? Offset(slot * 44, 0) : Offset.zero);
      var z = LineKit.pop(seg(rowLen, along - 6, along + 44)) * ((geo.row.length - 20 - along) / 30).clamp(0.0, 1.0);
      if (!s.mine && slot < 1) z *= 1 + 0.12 * (1 - slot.clamp(0.0, 1.0));
      if (z <= 0 || alpha <= 0) return;
      if (s.mine) {
        _me(canvas, at, z, clock, line, 0, page);
        return;
      }
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(z);
      canvas.drawCircle(Offset.zero, 20.5, Paint()..color = (s.more ? AppColors.raised : page).withValues(alpha: alpha));
      canvas.drawCircle(Offset.zero, 20.5, LineKit.stroke(4, line.withValues(alpha: alpha)));
      _label(canvas, s.label, 12.5, AppColors.textPrimary.withValues(alpha: alpha), 34);
      canvas.restore();
    }

    for (final s in state._gone.values) {
      if (p < 1) spot(s, LineKit.mix(state._from[s.id] ?? 0, -1, p), 1 - p);
    }
    final coming = back > 0;
    for (final s in state._now.values) {
      if (s.mine && coming) continue;
      spot(s, LineKit.mix(state._from[s.id] ?? s.slot, s.slot, p), 1);
    }

    if (onSide) {
      // The kept place turns slowly, waiting for you.
      final kept = seg(side, 0.6, 1) * (1 - seg(back, 0.6, 0.8));
      if (kept > 0) {
        canvas.save();
        canvas.translate(156, 0);
        canvas.drawCircle(Offset.zero, 22, Paint()..color = page.withValues(alpha: kept));
        canvas.rotate(clock * 16 * math.pi / 180);
        LinePath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 22))).dashed(canvas, LineKit.stroke(3, _amberEdge.withValues(alpha: kept))..strokeCap = StrokeCap.butt, 5, 5);
        canvas.restore();
      }
      final f = back > 0 ? LineKit.mix(0.24, 1, io(seg(back, 0.05, 0.8))) : 0.24 * io(seg(side, 0, 0.95));
      final at = _QueueWay.side.at(_QueueWay.side.length * f);
      final amber = seg(side, 0.1, 0.45) * (1 - seg(back, 0.3, 0.5));
      final land = 1 + 0.16 * math.sin(seg(back, 0.75, 1) * math.pi);
      _me(canvas, at, land * (state._draw.isCompleted ? 1 : seg(state._draw.value, 0.6, 0.9)), clock, line, amber, page);
    }
    canvas.restore();
  }

  void _label(Canvas canvas, String s, double size, Color color, double width) {
    final fit = s.length > 4 ? size * 4.6 / s.length : size;
    LineKit.text(canvas, s, Offset.zero, AppText.labelMedium.copyWith(fontSize: fit, color: color, fontWeight: FontWeight.w700));
  }

  void _me(Canvas canvas, Offset at, double z, double clock, Color line, double amber, Color page) {
    if (z <= 0) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(z);
    final h = (clock / 1.7) % 1;
    final edge = amber > 0.5 ? _amberEdge : line;
    if (state._clock.isAnimating) canvas.drawCircle(Offset.zero, 24 + 13 * h, LineKit.stroke(2.5, edge.withValues(alpha: 0.85 * (1 - h))));
    canvas.drawCircle(Offset.zero, 24, Paint()..color = Color.lerp(line, _amber, amber)!);
    canvas.drawCircle(Offset.zero, 24, LineKit.stroke(3, page));
    _label(canvas, mineLabel, 14, amber > 0.5 ? _onAmber : AppColors.onFill, 40);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_QueuePainter old) => true;
}

import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// The queue ring as a live heart-monitor line (board P14, D-100): ten beats
/// round the circle, the part from the top clockwise showing how close the turn
/// is. When [beat] is set the line flows round, a beat travels to the dot and
/// the middle gives a soft "lub-dub".
class HeartbeatRing extends StatefulWidget {
  const HeartbeatRing({
    super.key,
    required this.size,
    required this.value,
    required this.colors,
    required this.beat,
    required this.child,
  });

  final double size;

  /// 0 to 1: how much of the ring is done.
  final double value;
  final List<Color> colors;

  /// One heartbeat; null keeps the line still.
  final Duration? beat;
  final Widget child;

  @override
  State<HeartbeatRing> createState() => _HeartbeatRingState();
}

class _HeartbeatRingState extends State<HeartbeatRing> with TickerProviderStateMixin, ReplayOnShow {
  late final _grow = AnimationController(vsync: this);
  late final _pulse = AnimationController(vsync: this);
  double _from = 0;
  late double _to = widget.value;
  bool _opened = false;
  bool _still = false;

  double get _value => _from + (_to - _from) * Curves.easeOutCubic.transform(_grow.value);

  @override
  void onHidden() {
    if (_still) return;
    _from = 0;
    _opened = false;
    _grow.stop();
    _grow.value = 0;
    _pulse.stop();
    _pulse.value = 0;
  }

  /// D-102: the line draws in again every time the tab is shown.
  @override
  void onShown() {
    if (_still) return;
    _from = 0;
    _opened = false;
    _pulse.stop();
    _pulse.value = 0;
    _grow.duration = const Duration(milliseconds: 1800);
    _grow.forward(from: 0).whenComplete(() {
      _opened = true;
      if (mounted) _syncPulse();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _grow.stop();
      _grow.value = 1;
      _opened = true;
    } else if (!_opened && !_grow.isAnimating) {
      // Draws in when the tab opens.
      _grow.duration = const Duration(milliseconds: 1800);
      _grow.forward().whenComplete(() {
        _opened = true;
        if (mounted) _syncPulse();
      });
    }
    _syncPulse();
  }

  @override
  void didUpdateWidget(HeartbeatRing old) {
    super.didUpdateWidget(old);
    if (widget.value != _to) {
      // The queue moved: the line grows to the new point.
      _from = _value;
      _to = widget.value;
      if (_still) {
        _grow.value = 1;
      } else {
        _opened = true;
        _grow.duration = const Duration(seconds: 1);
        _grow.forward(from: 0);
      }
    }
    _syncPulse();
  }

  void _syncPulse() {
    final beat = widget.beat;
    if (_still || !_opened || beat == null) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating || _pulse.duration != beat) {
      _pulse.duration = beat;
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_grow, _pulse]),
          builder: (_, _) {
            final t = _pulse.value;
            double bump(double from, double to) => t > from && t < to ? math.sin((t - from) / (to - from) * math.pi) : 0;
            return Stack(children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _HeartbeatPainter(
                      value: _value,
                      colors: widget.colors,
                      phase: _pulse.isAnimating ? t : null,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Transform.scale(scale: 1 + 0.04 * bump(0, 0.16) + 0.02 * bump(0.16, 0.32), child: widget.child),
              ),
            ]);
          },
        ),
      );
}

class _HeartbeatPainter extends CustomPainter {
  const _HeartbeatPainter({required this.value, required this.colors, required this.phase});
  final double value;
  final List<Color> colors;

  /// 0 to 1 through the current heartbeat; null when still.
  final double? phase;

  /// One of the ten beats: (degrees, height out of a full spike of 14).
  static const _shape = <(double, double)>[
    (0, 0), (1.2, -2.6), (2.4, -2.5), (3.6, 0), (7.2, 0), (8.4, 4.2), (9.6, 14), (10.8, 2.7), //
    (12, -7.6), (13.2, -0.7), (14.4, 0), (18, 0), (19.2, 1.8), (20.4, 2.1), (21.6, 1.1), (22.8, 0), (36, 0),
  ];

  static double _wave(double degrees) {
    final d = degrees % 36;
    for (var i = 1; i < _shape.length; i++) {
      final (x1, y1) = _shape[i];
      if (d <= x1) {
        final (x0, y0) = _shape[i - 1];
        return y0 + (y1 - y0) * (d - x0) / (x1 - x0);
      }
    }
    return 0;
  }

  /// The point of the line at [degrees] clockwise from the top.
  Offset _point(Size size, double degrees) {
    final s = size.width / 216;
    final p = phase;
    // The line flows round by one beat per heartbeat.
    var height = 0.5 * _wave(degrees - 36 * (p ?? 0));
    if (p != null) {
      // The beat travelling from the top to the dot.
      final away = (degrees - p * value * 360).abs();
      if (away < 24) height *= 1 + 1.2 * (1 - away / 24) * math.min(1, math.sin(p * math.pi) * 2);
    }
    final r = (88 + height) * s;
    final a = degrees * math.pi / 180;
    return size.center(Offset.zero) + Offset(r * math.sin(a), -r * math.cos(a));
  }

  Path _line(Size size, double to) {
    final start = _point(size, 0);
    final path = Path()..moveTo(start.dx, start.dy);
    for (var d = 1.2; d < to; d += 1.2) {
      final p = _point(size, d);
      path.lineTo(p.dx, p.dy);
    }
    final end = _point(size, to);
    return path..lineTo(end.dx, end.dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 216;
    Paint stroke(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(_line(size, 360), stroke(3)..color = AppColors.dark ? const Color(0xFF1C433A) : AppColors.border);
    if (value <= 0) return;
    canvas.drawPath(
      _line(size, 360 * value),
      stroke(3.5)
        ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)
            .createShader(Offset.zero & size),
    );
    final tip = _point(size, 360 * value);
    canvas.drawCircle(tip, 6 * s, Paint()..color = AppColors.surface);
    canvas.drawCircle(tip, 4.5 * s, Paint()..color = colors.last);
  }

  @override
  bool shouldRepaint(_HeartbeatPainter old) => old.value != value || old.phase != phase || old.colors != colors;
}

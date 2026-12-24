import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/bottom_clearance.dart';

/// The empty Tokens tab (board P14, D-109): the line from the header becomes the doctor's stethoscope (Active) or rests
/// rolled up round a clock (Past). Changing the tab pulls the line in and draws the other one. The buttons stand still
/// above the bottom bar.
class TokensEmpty extends StatefulWidget {
  const TokensEmpty({super.key, required this.past});
  final bool past;

  @override
  State<TokensEmpty> createState() => _TokensEmptyState();
}

class _TokensEmptyState extends State<TokensEmpty> with TickerProviderStateMixin, ReplayOnShow {
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600), reverseDuration: const Duration(milliseconds: 550));
  late final _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300 * 4));
  late bool _past = widget.past;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _draw.value = 1;
      _beat.stop();
      _started = true;
    } else {
      if (!_started) _draw.forward();
      _started = true;
      if (!_beat.isAnimating) _beat.repeat();
    }
  }

  @override
  void didUpdateWidget(TokensEmpty old) {
    super.didUpdateWidget(old);
    if (old.past == widget.past) return;
    if (Motion.reduced(context)) {
      _past = widget.past;
      return;
    }
    _draw.reverse().whenComplete(() {
      if (!mounted) return;
      setState(() => _past = widget.past);
      _draw.forward(from: 0);
    });
  }

  @override
  void onHidden() {
    if (!Motion.reduced(context)) _draw.value = 0;
  }

  @override
  void onShown() {
    if (!Motion.reduced(context)) _draw.forward(from: 0);
  }

  @override
  void dispose() {
    _draw.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: Column(children: [
                ExcludeSemantics(
                  child: CustomPaint(
                    size: Size(box.maxWidth, math.max(130, box.maxHeight - MediaQuery.textScalerOf(context).scale(84))),
                    painter: _EmptyPainter(_draw, _beat, _past, AppColors.dark),
                  ),
                ),
                AnimatedSwitcher(
                  duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 300),
                  child: Padding(
                    key: ValueKey(widget.past),
                    padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                    child: Column(children: [
                      Text(widget.past ? 'No past visits yet' : 'No active tokens',
                          textAlign: TextAlign.center,
                          style: AppText.titleLarge.copyWith(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                      const SizedBox(height: 4),
                      Text(widget.past ? 'Finished visits will rest here' : 'The next checkup starts with a token',
                          textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(fontSize: 14, color: AppColors.textSecondary)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, bottomClearance(context)),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: FilledButton(onPressed: () => context.push('/search'), child: const FittedBox(child: Text('Find a clinic'))),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    side: BorderSide(color: AppColors.accent, width: 2)),
                onPressed: () => context.push('/search?tab=doctors'),
                child: const FittedBox(child: Text('By doctor')),
              ),
            ),
          ]),
        ),
      ]);
}

class _EmptyPainter extends CustomPainter {
  _EmptyPainter(this.draw, this.beat, this.past, this.dark) : super(repaint: Listenable.merge([draw, beat]));
  final Animation<double> draw, beat;
  final bool past, dark;

  // The board's drawing, 390 wide; the header ends at 160.
  static final _left = LinePath.svg('M112 -200V210C112 280 195 262 195 322');
  static final _right = LinePath.svg('M278 -200V210C278 280 195 262 195 322');
  static final _stem = LinePath.svg('M195 318V352Q195 384 163 384H90Q58 384 58 416V460Q58 492 90 492H137');
  static final _bead = LinePath.svg('M112 120V210C112 280 195 262 195 322V352Q195 384 163 384H90Q58 384 58 416V460Q58 492 90 492H137');
  static final _roll = () {
    final p = Path()
      ..moveTo(323, -200)
      ..lineTo(323, 380);
    for (var i = 1; i <= 120; i++) {
      final a = i / 120 * math.pi * 5, r = 128 - i / 120 * 76;
      p.lineTo(195 + r * math.cos(a), 380 + r * math.sin(a));
    }
    return LinePath(p);
  }();
  static final _heart = LineKit.svg('M0 24C-20 10-27 1-27-9-27-18-20-24-13-24-7-24-2-21 0-16 2-21 7-24 13-24 20-24 27-18 27-9 27 1 20 10 0 24z');

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / 390, size.height / 440);
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - 390 * s) / 2, (size.height - 440 * s) / 2);
    canvas.scale(s);
    canvas.translate(0, -146);
    final p = draw.value, ink = LineKit.stroke(15);
    final page = dark ? AppColors.background : AppColors.surface;
    if (past) {
      // The straight part above the header counts for a third of the length.
      _roll.draw(canvas, ink, p <= 0 ? 0 : LineKit.mix(320 / _roll.length, 1, LineKit.io(p)));
      final z = LineKit.pop(LineKit.seg(p, 0.85, 1));
      if (z > 0) {
        canvas.translate(195, 380);
        canvas.scale(z);
        // The clock's minute hand goes round once in a while.
        final turn = LineKit.io(LineKit.seg(beat.value, 0.5, 0.9)) * 2 * math.pi;
        canvas.drawLine(Offset.zero, const Offset(12, 8), LineKit.stroke(7));
        canvas.rotate(turn);
        canvas.drawLine(Offset.zero, const Offset(0, -17), LineKit.stroke(7));
      }
      return;
    }
    final arms = p <= 0 ? 0.0 : LineKit.mix(0.6, 1, LineKit.io(LineKit.seg(p, 0, 0.45)));
    _left.draw(canvas, ink, arms);
    _right.draw(canvas, ink, arms);
    _stem.draw(canvas, ink, LineKit.io(LineKit.seg(p, 0.38, 0.92)));
    final z = LineKit.pop(LineKit.seg(p, 0.85, 1));
    if (p >= 1) {
      final d = beat.value * (_bead.length * 1.8);
      if (d < _bead.length - 30) canvas.drawPath(_bead.cut(d, d + 26), LineKit.stroke(4, AppColors.onFill));
    }
    if (z <= 0) return;
    canvas.translate(195, 492);
    canvas.scale(z);
    // Two soft beats every 1.3 s.
    final u = (beat.value * 4) % 1;
    double hit(double at) => math.sin(LineKit.seg(u, at, at + 0.16) * math.pi);
    final b = hit(0) + 0.7 * hit(0.2);
    final ring = LineKit.seg(u, 0.05, 0.6);
    if (p >= 1 && ring > 0 && ring < 1) {
      canvas.drawCircle(Offset.zero, 62 + 18 * ring, LineKit.stroke(4, LineKit.color.withValues(alpha: 0.35 * (1 - ring))));
    }
    canvas.drawCircle(Offset.zero, 58, Paint()..color = page);
    canvas.drawCircle(Offset.zero, 58, ink);
    canvas.scale(1 + 0.12 * b);
    canvas.drawPath(_heart, Paint()..color = LineKit.color);
  }

  @override
  bool shouldRepaint(_EmptyPainter old) => old.past != past || old.dark != dark;
}

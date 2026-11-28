import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The two empty screens of the Tokens tab (board P14, D-70): a small floating
/// picture, a title and a line. Active also offers both searches.
class TokensEmpty extends StatelessWidget {
  const TokensEmpty({super.key, required this.past});
  final bool past;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 40, 30, Gap.lg),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Floating(
          child: ExcludeSemantics(
            child: CustomPaint(size: const Size(200, 170), painter: past ? const _PastPainter() : const _TicketPainter()),
          ),
        ),
        const SizedBox(height: 26),
        Text(past ? 'No past visits yet' : 'No active tokens',
            textAlign: TextAlign.center, style: AppText.titleLarge.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: Gap.sm),
        Text(
            past
                ? 'Finished, missed and cancelled tokens for your whole family will show here.'
                : 'Book a token and watch your turn come closer here, live.',
            textAlign: TextAlign.center,
            style: AppText.bodyMedium.copyWith(fontSize: 15, height: 1.5)),
        if (!past) ...[
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 54), padding: const EdgeInsets.symmetric(horizontal: 26)),
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded, size: 20),
            label: const Text('Find a clinic'),
          ),
          const SizedBox(height: Gap.sm),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => context.push('/search?tab=doctors'),
            child: const Text('Search by doctor ›'),
          ),
        ],
      ]),
    );
  }
}

/// Drifts gently up and down; still when the phone asks for less motion.
class _Floating extends StatefulWidget {
  const _Floating({required this.child});
  final Widget child;

  @override
  State<_Floating> createState() => _FloatingState();
}

class _FloatingState extends State<_Floating> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(offset: Offset(0, -6 * Curves.easeInOut.transform(_c.value)), child: child),
        child: widget.child,
      );
}

/// A forest ticket with a "?" on a pale circle (drawn in 200 x 170).
class _TicketPainter extends CustomPainter {
  const _TicketPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(100, 88);
    final fill = Paint()..color = AppColors.primaryContainer;
    canvas.drawCircle(c, 78, fill);
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = AppColors.primarySoft.withValues(alpha: 0.5);
    const step = 2 * math.pi / 23;
    for (var i = 0; i < 23; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: 58), i * step, step * 0.35, false, dash);
    }
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-8 * math.pi / 180);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(56, 56, 88, 64), const Radius.circular(12)),
        Paint()..color = AppColors.primary);
    canvas.drawCircle(const Offset(56, 88), 9, fill);
    canvas.drawCircle(const Offset(144, 88), 9, fill);
    final tear = Paint()
      ..color = AppColors.primaryLight
      ..strokeWidth = 2;
    for (var y = 66.0; y < 110; y += 8) {
      canvas.drawLine(Offset(78, y), Offset(78, math.min(y + 4, 110)), tear);
    }
    void text(String value, double y, double fontSize, Color color) {
      final p = TextPainter(
        text: TextSpan(text: value, style: AppText.labelLarge.copyWith(fontSize: fontSize, color: color, fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, Offset(112 - p.width / 2, y - p.height / 2));
    }

    text('TOKEN', 80, 11, AppColors.primarySoft);
    text('?', 98, 20, AppColors.onPrimary);
    canvas.restore();
    for (final dot in const [(166.0, 40.0, 6.0), (30.0, 132.0, 5.0), (176.0, 128.0, 3.5)]) {
      final (x, y, r) = dot;
      canvas.drawCircle(Offset(x, y), r, Paint()..color = AppColors.primary.withValues(alpha: 0.25));
    }
  }

  @override
  bool shouldRepaint(_TicketPainter old) => false;
}

/// A short stack of visit cards with a clock (drawn in 200 x 170).
class _PastPainter extends CustomPainter {
  const _PastPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(const Offset(100, 88), 78, Paint()..color = AppColors.cream);
    final white = Paint()..color = AppColors.surface;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = AppColors.border;
    for (final r in const [Rect.fromLTWH(58, 44, 84, 20), Rect.fromLTWH(50, 70, 100, 24), Rect.fromLTWH(58, 100, 84, 20)]) {
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(8));
      canvas.drawRRect(rr, white);
      canvas.drawRRect(rr, edge);
    }
    canvas.drawCircle(const Offset(66, 82), 6, Paint()..color = AppColors.successContainer);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(78, 79, 48, 6), const Radius.circular(3)), Paint()..color = AppColors.border);
    const clock = Offset(142, 120);
    canvas.drawCircle(clock, 24, Paint()..color = AppColors.primary);
    final hands = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = AppColors.onPrimary;
    canvas.drawCircle(clock, 16, hands);
    canvas.drawPath(Path()..moveTo(142, 111)..lineTo(142, 120)..lineTo(148, 124), hands);
  }

  @override
  bool shouldRepaint(_PastPainter old) => false;
}

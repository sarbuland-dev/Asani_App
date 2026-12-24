import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// The envelope of the login pages (board P10, D-109), drawn round (0, 0), 210 wide. Its letter carries the logo first
/// and the six digits later.
class EnvelopeState {
  const EnvelopeState({this.open = 1, this.shift = Offset.zero, this.turn = 0, this.opacity = 1, this.digits, this.tick = 0});

  /// 0 closed with the seal, 1 open with the letter out.
  final double open;

  /// Flying away or coming in.
  final Offset shift;
  final double turn;
  final double opacity;

  /// The typed code; null shows the logo on the letter.
  final String? digits;

  /// The round tick on the front once the code was right.
  final double tick;
}

class EnvelopePainter extends CustomPainter {
  EnvelopePainter({required this.state, required this.clock, required this.scale, required Listenable repaint}) : super(repaint: repaint);
  final EnvelopeState Function() state;

  /// Seconds, for the soft floating.
  final double Function() clock;
  final double scale;

  static final _front = LineKit.svg('M-105 -58L-12 16Q0 25 12 16L105 -58V66a14 14 0 0 1 -14 14H-91a14 14 0 0 1 -14 -14z');
  static final _inside = LineKit.svg('M-105 -60H105V66a14 14 0 0 1 -14 14H-91a14 14 0 0 1 -14 -14z');
  static final _folds = LineKit.svg('M-101 75L-18 12M101 75L18 12');
  static final _flap = LineKit.svg('M-105 -60H105L12 14Q0 24 -12 14z');
  static final _flapBack = LineKit.svg('M-105 -60L0 22L105 -60z');
  static final _logo = LineKit.svg('M43.8 34.3A22 22 0 1 0 60.9 62.8M62 34V64Q62 80 75 74L86 62');

  static void logo(Canvas canvas, double s, Color c) {
    canvas.save();
    canvas.scale(s);
    canvas.translate(-48, -54);
    canvas.drawPath(_logo, LineKit.stroke(13, c));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = state();
    canvas.translate(size.width / 2, size.height * 0.6);
    canvas.scale(scale);
    Paint fill(Color c) => Paint()..color = c;
    canvas.drawOval(Rect.fromCenter(center: const Offset(0, 98), width: 172, height: 18), fill(AppColors.primaryDeep.withValues(alpha: 0.4 * e.opacity)));
    if (e.opacity <= 0) return;
    final box = const Rect.fromLTRB(-130, -150, 130, 130);
    canvas.save();
    canvas.translate(e.shift.dx, e.shift.dy + math.sin(clock() * 1.8) * 5);
    canvas.rotate(e.turn * math.pi / 180);
    final layer = e.opacity < 1;
    if (layer) canvas.saveLayer(box, Paint()..color = Colors.black.withValues(alpha: e.opacity));
    final [light, shade, inside, back, fold] = AppColors.envelope;
    final f = 1 - 2 * e.open;
    canvas.drawPath(_inside, fill(inside));
    if (f < 0) {
      // The open flap stands up behind the letter.
      canvas.save();
      canvas.translate(0, -60);
      canvas.scale(1, f);
      canvas.translate(0, 60);
      canvas.drawPath(_flapBack, fill(back));
      canvas.restore();
    }

    // The letter.
    canvas.save();
    canvas.translate(0, -58 * (e.open * 1.6 - 0.6).clamp(0.0, 1.0));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-86, -62, 172, 124), const Radius.circular(12)), fill(Colors.white));
    if (e.digits case final digits?) {
      for (var i = 0; i < 6; i++) {
        final x = -62.5 + i * 25;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, -24), width: 20, height: 30), const Radius.circular(6)), fill(LightColors.primaryContainer));
        if (i < digits.length) {
          LineKit.text(canvas, digits[i], Offset(x, -24), AppText.labelLarge.copyWith(fontSize: 19, height: 1.2, fontWeight: FontWeight.w800, color: AppColors.primary));
        }
      }
    } else {
      canvas.translate(0, -20);
      canvas.drawCircle(Offset.zero, 25, fill(AppColors.cream));
      logo(canvas, 0.45, AppColors.primary);
    }
    canvas.restore();

    canvas.drawPath(
        _front,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [light, shade])
              .createShader(const Rect.fromLTRB(-105, -58, 105, 80)));
    canvas.drawPath(_folds, LineKit.stroke(1.5, fold));
    if (f > 0) {
      canvas.save();
      canvas.translate(0, -60);
      canvas.scale(1, f);
      canvas.translate(0, 60);
      canvas.drawPath(_flap, fill(light));
      canvas.drawPath(_flap, LineKit.stroke(1.2, fold));
      canvas.restore();
    }
    final seal = (1 - e.open * 4).clamp(0.0, 1.0);
    if (seal > 0) {
      canvas.save();
      canvas.translate(0, 14);
      canvas.scale(seal);
      canvas.drawCircle(Offset.zero, 23, fill(AppColors.primary));
      canvas.drawCircle(Offset.zero, 19, LineKit.stroke(1, AppColors.cream.withValues(alpha: 0.4)));
      logo(canvas, 0.4, AppColors.cream);
      canvas.restore();
    }
    if (e.tick > 0) {
      canvas.save();
      canvas.translate(0, 34);
      canvas.scale(LineKit.pop(e.tick));
      canvas.drawCircle(Offset.zero, 25, fill(AppColors.cream));
      canvas.drawCircle(Offset.zero, 25, LineKit.stroke(3, AppColors.primary));
      canvas.drawPath(LineKit.svg('M-13 1L-4 10L13 -9'), LineKit.stroke(5.5, AppColors.primary));
      canvas.restore();
    }
    if (layer) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(EnvelopePainter old) => true;
}

/// The green top of both login pages: the envelope, a title and a line under it. [small] is the size with the keyboard
/// up; the change takes 0.6 s.
class LoginHero extends StatelessWidget {
  const LoginHero({super.key, required this.small, required this.height, required this.title, required this.subtitle, required this.envelope, this.onBack});
  final bool small;

  /// Height of the page without the keyboard.
  final double height;
  final String title;
  final Widget subtitle;
  final EnvelopePainter Function(double scale) envelope;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final still = Motion.reduced(context);
    // Low phones get a smaller envelope, so the field and the button stay in sight.
    final tight = height < 640;
    final full = math.max(170.0, height * 0.64 - 160), little = tight ? 96.0 : 166.0;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppColors.headerBox(36),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: small ? 1 : 0),
        duration: still ? Duration.zero : const Duration(milliseconds: 600),
        curve: Curves.easeInOutCubic,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
          child: AnimatedSwitcher(
            duration: still ? Duration.zero : const Duration(milliseconds: 260),
            layoutBuilder: (now, old) => Stack(alignment: Alignment.topCenter, children: [...old, ?now]),
            child: Column(key: ValueKey(title), children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  liveRegion: true,
                  child: Text(title,
                      style: AppText.headline.copyWith(fontSize: 28, height: 1.2, color: AppColors.onPrimary, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                ),
              ),
              const SizedBox(height: 4),
              DefaultTextStyle(
                  style: AppText.bodyLarge.copyWith(fontSize: 14.5, color: AppColors.onPrimaryMuted), textAlign: TextAlign.center, child: subtitle),
            ]),
          ),
        ),
        builder: (context, k, child) {
          final art = LineKit.mix(full, little, k);
          return Stack(children: [
            Column(children: [
              ExcludeSemantics(
                child: SizedBox(width: double.infinity, height: art, child: CustomPaint(painter: envelope(LineKit.mix(1.12 * math.min(1, full / 380), 0.62 * little / 166, k)))),
              ),
              child!,
              SizedBox(height: LineKit.mix(64, 24, k)),
            ]),
            if (onBack != null) Positioned(left: 20, top: MediaQuery.paddingOf(context).top + 4, child: HeaderBackButton(onPressed: onBack)),
          ]);
        },
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/appearance.dart';

/// S-21 Appearance (board P18): a hanging lamp. Pull the brass cord down to switch. Lamp on = Light, lamp off = Dark.
/// A tap does nothing; a short pull springs back; a full pull switches and the new theme spreads from the bulb.
Future<void> showAppearanceSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x80001412),
      elevation: 0,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => const AppearanceSheet(),
    );

class AppearanceSheet extends ConsumerStatefulWidget {
  const AppearanceSheet({super.key});

  @override
  ConsumerState<AppearanceSheet> createState() => _AppearanceSheetState();
}

class _AppearanceSheetState extends ConsumerState<AppearanceSheet> with TickerProviderStateMixin {
  static const _full = 40.0; // pull needed to switch, in lamp units (about 40 px on the board's 1.5 scale: 27 units)
  late final _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final _flicker = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final _hint = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  final _bulbKey = GlobalKey();
  double _pull = 0; // lamp units
  double _released = 0;
  bool _dragging = false;
  bool _busy = false;
  late bool _lampOn = !AppColors.dark;

  @override
  void initState() {
    super.initState();
    _back.addListener(() => setState(() => _pull = _released * (1 - Curves.easeOutBack.transform(_back.value)).clamp(0.0, 1.0)));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _hint.stop();
    } else if (!_hint.isAnimating) {
      _hint.repeat();
    }
  }

  @override
  void dispose() {
    _sway.dispose();
    _back.dispose();
    _flicker.dispose();
    _hint.dispose();
    super.dispose();
  }

  Offset _bulbCentre() {
    final box = _bulbKey.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero));
  }

  Future<void> _release(double scale) async {
    final still = MediaQuery.disableAnimationsOf(context);
    final full = _pull >= _full * 0.65;
    _dragging = false;
    _released = _pull;
    if (!full || _busy) {
      still ? setState(() => _pull = 0) : _back.forward(from: 0);
      return;
    }
    _busy = true;
    final goDark = _lampOn;
    setState(() => _lampOn = !goDark);
    if (!still) {
      _back.forward(from: 0);
      _sway.forward(from: 0);
      if (!goDark) await _flicker.forward(from: 0);
    } else {
      setState(() => _pull = 0);
    }
    if (!mounted) return;
    await changeAppearance(ref, goDark ? Appearance.dark : Appearance.light, _bulbCentre());
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.dark;
    final bg = dark ? const Color(0xFF0B2B26) : Colors.white;
    final sub = dark ? const Color(0xFF8EB69B) : AppColors.textSecondary;
    final ink = dark ? const Color(0xFFDAF1DE) : const Color(0xFF1A2A27);
    final width = MediaQuery.sizeOf(context).width;
    final scale = math.min(width, 286) / 260; // board P18: the lamp is about 286 px wide, centred
    final dx = (width - 260 * scale) / 2;
    return SizedBox(
      height: 520,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: ColoredBox(
          color: bg,
          child: Stack(children: [
            Positioned(
              left: dx,
              top: 0,
              child: AnimatedBuilder(
                animation: Listenable.merge([_sway, _hint, _flicker]),
                builder: (_, _) {
                  final t = _sway.value;
                  // Swing: 6, -4, 2.5, -1, 0 degrees, damped.
                  final angle = t == 0 || t == 1 ? 0.0 : math.sin(t * math.pi * 4) * (1 - t) * 6 * math.pi / 180;
                  final f = _flicker.isAnimating ? const [1.0, 0.2, 1.0, 0.4, 1.0][(_flicker.value * 4.99).floor()] : 1.0;
                  return Transform(
                    transform: Matrix4.rotationZ(angle),
                    origin: Offset(130 * scale, 0),
                    child: CustomPaint(
                      size: Size(260 * scale, 300 * scale),
                      painter: _LampPainter(on: _lampOn, bulbGlow: _lampOn ? f : 1, pull: _pull, dragging: _dragging, hint: _hint.value, dark: dark),
                    ),
                  );
                },
              ),
            ),
            // The bulb's spot, for the reveal.
            Positioned(left: dx + 130 * scale - 1, top: 131 * scale - 1, child: SizedBox(key: _bulbKey, width: 2, height: 2)),
            // The brass knob: only a pull down does anything.
            Positioned(
              left: dx + (168 - 22) * scale,
              top: (180 + _pull) * scale,
              width: 44 * scale,
              height: 44 * scale,
              child: Semantics(
                button: true,
                label: 'Lamp cord. Pull down to switch between light and dark.',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => setState(() {
                    _dragging = true;
                    _back.stop();
                  }),
                  onVerticalDragUpdate: (d) => setState(() => _pull = (_pull + d.delta.dy / scale).clamp(0.0, 55.0)),
                  onVerticalDragEnd: (_) => _release(scale),
                  onVerticalDragCancel: () => _release(scale),
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: dark ? const Color(0xFF235347) : AppColors.border, borderRadius: BorderRadius.circular(4)))),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 300 * scale + 14,
              child: Column(children: [
                Text(_lampOn ? 'Light is on' : 'Lights off', style: TextStyle(fontFamily: 'Inter', fontSize: 22, fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.2, decoration: TextDecoration.none)),
                const SizedBox(height: 6),
                Text(_lampOn ? 'Pull the cord down for dark' : 'Pull the cord down for light',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w400, color: sub, decoration: TextDecoration.none)),
              ]),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 30,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF051F20) : const Color(0xFFFAF8F3),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: dark ? const Color(0xFF163832) : AppColors.border),
                ),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: dark ? const Color(0xFF163832) : const Color(0xFFF0EDE4), borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.vertical_align_bottom_rounded, size: 22, color: dark ? const Color(0xFFDAF1DE) : const Color(0xFF004741)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Hold the brass knob and pull down', style: TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w700, color: ink, decoration: TextDecoration.none)),
                      const SizedBox(height: 2),
                      Text('Pull it like a real lamp cord. A tap won\'t switch it.', style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w400, color: sub, decoration: TextDecoration.none)),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The lamp, drawn on the board's 260 x 300 face.
class _LampPainter extends CustomPainter {
  _LampPainter({required this.on, required this.bulbGlow, required this.pull, required this.dragging, required this.hint, required this.dark});
  final bool on;
  final double bulbGlow; // 0..1 flicker
  final double pull; // lamp units
  final bool dragging;
  final double hint; // 0..1 loop
  final bool dark;

  static const _brass = LinearGradient(colors: [Color(0xFF6B5A3A), Color(0xFFD8B878), Color(0xFF6B5A3A)], stops: [0, 0.45, 1]);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 260);
    Paint fill(Color c) => Paint()..color = c;
    Paint gradient(Rect r, Gradient g) => Paint()..shader = g.createShader(r);

    if (on) {
      final cone = Path()
        ..moveTo(104, 122)
        ..lineTo(156, 122)
        ..lineTo(262, 300)
        ..lineTo(-2, 300)
        ..close();
      canvas.drawPath(
        cone,
        gradient(const Rect.fromLTWH(0, 122, 260, 178), LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0x99FFE296).withValues(alpha: 0.6 * bulbGlow), const Color(0x00FFE296)])),
      );
    }
    final brassRect1 = const Rect.fromLTWH(112, 0, 36, 7);
    canvas.drawRRect(RRect.fromRectAndRadius(brassRect1, const Radius.circular(3)), gradient(brassRect1, _brass));
    canvas.drawLine(const Offset(130, 7), const Offset(130, 62), Paint()..color = const Color(0xFF24302D)..strokeWidth = 2);
    final brassRect2 = const Rect.fromLTWH(122, 60, 16, 14);
    canvas.drawRRect(RRect.fromRectAndRadius(brassRect2, const Radius.circular(3)), gradient(brassRect2, _brass));

    final shade = Path()
      ..moveTo(130, 70)
      ..cubicTo(92, 72, 72, 92, 68, 122)
      ..lineTo(192, 122)
      ..cubicTo(188, 92, 168, 72, 130, 70)
      ..close();
    canvas.drawPath(
      shade,
      gradient(shade.getBounds(), const LinearGradient(colors: [Color(0xFF00332E), Color(0xFF0F6A60), Color(0xFF004741), Color(0xFF00221F)], stops: [0, 0.35, 0.55, 1])),
    );
    canvas.drawPath(
      Path()
        ..moveTo(100, 82)
        ..cubicTo(90, 90, 84, 102, 82, 114),
      Paint()
        ..color = const Color(0x47FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    final rim = Rect.fromCenter(center: const Offset(130, 122), width: 124, height: 14);
    canvas.drawOval(rim, on ? gradient(rim, const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3D0), Color(0xFFF3C98B)])) : fill(const Color(0xFF1B3A35)));
    canvas.drawOval(rim, Paint()..color = const Color(0xFF00221F)..style = PaintingStyle.stroke..strokeWidth = 1.5);

    if (on) {
      final glow = Rect.fromCircle(center: const Offset(130, 130), radius: 50);
      canvas.drawCircle(
        const Offset(130, 130),
        50,
        gradient(glow, RadialGradient(colors: [const Color(0xE6FFE296).withValues(alpha: 0.9 * bulbGlow), const Color(0x47FFE296).withValues(alpha: 0.28 * bulbGlow), const Color(0x00FFE296)], stops: const [0, 0.4, 1])),
      );
    }
    final bulb = Rect.fromCenter(center: const Offset(130, 131), width: 28, height: 24);
    canvas.drawOval(
      bulb,
      gradient(
        bulb,
        RadialGradient(
          center: const Alignment(-0.1, -0.2),
          colors: on ? [Color.lerp(const Color(0xFF9AA8A3), const Color(0xFFFFFDF2), bulbGlow)!, Color.lerp(const Color(0xFF5E6E69), const Color(0xFFFFD978), bulbGlow)!] : const [Color(0xFF9AA8A3), Color(0xFF5E6E69)],
        ),
      ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(124, 130)
        ..relativeQuadraticBezierTo(3, -5, 6, 0)
        ..relativeQuadraticBezierTo(3, 5, 6, 0),
      Paint()
        ..color = on ? const Color(0xFFE39A2E) : const Color(0xFF3E4A47)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Pull cord: bracket, ring, bead chain and knob.
    canvas.drawPath(
      Path()
        ..moveTo(163.5, 121.6)
        ..lineTo(163.5, 125.5)
        ..quadraticBezierTo(168, 128, 172.5, 125.5)
        ..lineTo(172.5, 121.4),
      gradient(const Rect.fromLTWH(163, 121, 10, 8), _brass),
    );
    canvas.drawCircle(const Offset(168, 128.5), 2.6, Paint()..color = const Color(0xFFB8A06A)..style = PaintingStyle.stroke..strokeWidth = 1.4);
    final chain = fill(const Color(0xFFC9AE72));
    for (var y = 131.5; y <= 184 + pull; y += 3.6) {
      canvas.drawCircle(Offset(168, y), 1.2, chain);
    }
    canvas.save();
    canvas.translate(0, pull);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(166.6, 183, 2.8, 5), const Radius.circular(1)), fill(const Color(0xFF8A6A36)));
    const knob = Rect.fromLTWH(162, 187, 12, 20);
    canvas.drawRRect(
      RRect.fromRectAndRadius(knob, const Radius.circular(6)),
      gradient(knob, const LinearGradient(colors: [Color(0xFF8A6A36), Color(0xFFE6C27E), Color(0xFF8A6A36)], stops: [0, 0.5, 1])),
    );
    canvas.drawLine(const Offset(164.5, 192), const Offset(164.5, 202), Paint()..color = const Color(0x73FFFFFF)..strokeWidth = 1.4..strokeCap = StrokeCap.round);
    if (dragging) {
      canvas.drawCircle(const Offset(168, 197), 11, fill(const Color(0x59FFFFFF)));
      canvas.drawCircle(const Offset(168, 197), 11, Paint()..color = const Color(0xE6FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
    canvas.restore();

    // Two arrows pulse downward under the knob.
    final arrow = Paint()
      ..color = dark ? const Color(0xFF8EB69B) : const Color(0xFF004741)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < 2; i++) {
      final phase = ((hint - i * 0.125) % 1 + 1) % 1;
      final k = 0.5 - 0.5 * math.cos(phase * 2 * math.pi);
      final y = 214.0 + i * 8 + pull + (-3 + 5 * k);
      arrow.color = arrow.color.withValues(alpha: 0.15 + 0.85 * k);
      canvas.drawPath(
        Path()
          ..moveTo(163, y)
          ..relativeLineTo(5, 5)
          ..relativeLineTo(5, -5),
        arrow,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LampPainter old) => true;
}

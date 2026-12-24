import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// The line round a face (boards P17 and P17b): it comes down from the header, draws a head and shoulders with the
/// person's letters in it, and opens into a big ring when there is a photo. Drawn on a 390 wide page; [top] is where the
/// page starts under the header.
abstract final class PortraitPath {
  static const top = 132.0;
  static const ringCenter = Offset(195, 306);
  static const ringRadius = 122.0;

  static ({Offset center, double radius}) ring(double k) => (center: Offset(195, LineKit.mix(292, 306, k)), radius: LineKit.mix(72, 122, k));

  /// [k] 0 = head and shoulders, 1 = ring. [from] and [to] are the ends of the round part, in pixels along the line.
  /// With [knob] the line does not end on the right but bends back to that x: the zoom line of "Fit your photo".
  static ({LinePath line, double from, double to}) at(double k, {double? knob}) {
    double m(double a, double b) => LineKit.mix(a, b, k);
    final cy = m(292, 306), r = m(72, 122), an = m(27, 3.4) * math.pi / 180, b = m(486, 478);
    final lx = 195 - r * math.sin(an), ey = cy + r * math.cos(an);
    final p = [Offset(106, b), Offset(m(88, 130), m(416, b)), Offset(m(146, 158), m(404, b - 1)), Offset(m(180, 176), m(397, b - 3)), Offset(m(178, lx), m(378, ey + 22))];
    Offset o(Offset q) => Offset(390 - q.dx, q.dy);
    void c(Path path, Offset a, Offset b, Offset d) => path.cubicTo(a.dx, a.dy, b.dx, b.dy, d.dx, d.dy);
    Path start() {
      final path = Path()
        ..moveTo(44, 126)
        ..lineTo(44, b - 32)
        ..quadraticBezierTo(44, b, 76, b);
      c(path, p[0], p[1], p[2]);
      c(path, p[3], p[4], Offset(lx, ey));
      return path;
    }

    void arc(Path path) => path.arcToPoint(Offset(390 - lx, ey), radius: Radius.circular(r), largeArc: true);
    final from = LinePath(start()).length;
    final half = start();
    arc(half);
    final to = LinePath(half).length;
    final full = start();
    arc(full);
    c(full, o(p[4]), o(p[3]), o(p[2]));
    c(full, o(p[1]), o(p[0]), Offset(314, b));
    full.quadraticBezierTo(346, b, 346, b + 32);
    if (knob == null) {
      full.lineTo(346, 591);
    } else {
      full
        ..lineTo(346, 572)
        ..quadraticBezierTo(346, 604, 314, 604)
        ..lineTo(knob, 604);
    }
    return (line: LinePath(full), from: from, to: to);
  }
}

/// How the portrait comes on the page.
enum PortraitEntry {
  /// The line runs down from the header and draws it.
  draw,

  /// The ring is already there (it moved in from the page before); the line runs out of both its ends.
  ring,
}

class PortraitView extends StatefulWidget {
  const PortraitView({super.key, required this.initials, required this.photo, required this.title, required this.caption, this.entry = PortraitEntry.draw, this.wait = Duration.zero, this.tick = false});
  final String initials;
  final Uint8List? photo;
  final String title;
  final String caption;
  final PortraitEntry entry;
  final Duration wait;

  /// The tick at the end of the line.
  final bool tick;

  @override
  State<PortraitView> createState() => PortraitViewState();
}

class PortraitViewState extends State<PortraitView> with TickerProviderStateMixin {
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400), value: widget.entry == PortraitEntry.ring ? 1 : 0);
  late final _window = AnimationController(vsync: this, duration: const Duration(milliseconds: 700), value: widget.entry == PortraitEntry.ring ? 0 : 1);
  late final _k = AnimationController(vsync: this, duration: const Duration(milliseconds: 850), value: widget.photo == null && widget.entry == PortraitEntry.draw ? 0 : 1);
  late final _tick = AnimationController(vsync: this, duration: const Duration(milliseconds: 350), value: widget.tick ? 1 : 0);
  late final _bead = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  bool _on = false;

  bool get _still => Motion.reduced(context);

  Future<void> _to(AnimationController c, double v) {
    if (_still) {
      c.value = v;
      return Future.value();
    }
    return c.animateTo(v).orCancel.catchError((_) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) return;
    _on = true;
    unawaited(_start());
  }

  Future<void> _start() async {
    if (!_still) await Future<void>.delayed(widget.wait);
    if (!mounted) return;
    await Future.wait([_to(_draw, 1), _to(_window, 1), if (widget.photo == null) _to(_k, 0)]);
    if (mounted && !_still) unawaited(_bead.repeat().orCancel.catchError((_) {}));
  }

  @override
  void didUpdateWidget(PortraitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.photo == null) != (widget.photo == null)) unawaited(_to(_k, widget.photo == null ? 0 : 1));
    if (oldWidget.tick != widget.tick) unawaited(_to(_tick, widget.tick ? 1 : 0));
  }

  /// The photo comes back from "Fit your photo", where the ring stands at the same place: the line runs out of it again.
  void fromRing() {
    if (_still) return;
    _k.value = 1;
    _window.value = 0;
    unawaited(_to(_window, 1));
  }

  /// Both ends of the line go into the ring.
  Future<void> close() {
    _bead.stop();
    return _to(_window, 0);
  }

  /// The middle of the ring on the screen and the scale of the page.
  ({Offset center, double radius}) ringOnScreen() {
    final box = context.findRenderObject()! as RenderBox;
    final s = scaleFor(box.size), r = PortraitPath.ring(_k.value);
    return (center: box.localToGlobal(_place(box.size, s, r.center)), radius: r.radius * s);
  }

  static double scaleFor(Size size) => math.min(size.width / 390, size.height / 488);
  static Offset _place(Size size, double s, Offset p) => Offset((size.width - 390 * s) / 2 + p.dx * s, (p.dy - PortraitPath.top) * s);

  @override
  void dispose() {
    for (final c in [_draw, _window, _k, _tick, _bead]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest, s = scaleFor(size);
        return ClipRect(
          child: AnimatedBuilder(
            animation: Listenable.merge([_k, _draw]),
            builder: (context, _) {
              final k = LineKit.io(_k.value), r = PortraitPath.ring(k), at = _place(size, s, r.center);
              final inner = (r.radius - 7.5) * s;
              final shown = LineKit.seg(_draw.value, 0.62, 0.9), words = LineKit.seg(_draw.value, 0.7, 1);
              return Stack(children: [
                Positioned(
                  left: at.dx - inner,
                  top: at.dy - inner,
                  width: inner * 2,
                  height: inner * 2,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: shown,
                      child: Stack(fit: StackFit.expand, children: [
                        LetterDisc(widget.initials),
                        if (widget.photo != null)
                          Transform.scale(
                            scale: _window.value < 1 ? 1 : LineKit.out(_k.value),
                            child: ClipOval(child: Image.memory(widget.photo!, fit: BoxFit.cover, gaplessPlayback: true)),
                          ),
                      ]),
                    ),
                  ),
                ),
                Positioned.fill(child: CustomPaint(painter: _PortraitPainter(this, s))),
                Positioned(
                  left: 60 * s,
                  right: 60 * s,
                  top: (LineKit.mix(528, 524, k) - PortraitPath.top) * s,
                  child: Opacity(
                    opacity: words,
                    child: Semantics(
                      liveRegion: true,
                      child: AnimatedSwitcher(
                        duration: _still ? Duration.zero : Motion.base,
                        child: Column(key: ValueKey('${widget.title}|${widget.caption}'), children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(widget.title, style: AppText.titleLarge.copyWith(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                          ),
                          const SizedBox(height: 2),
                          Text(widget.caption, textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(fontSize: 14, color: AppColors.textSecondary)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]);
            },
          ),
        );
      });
}

/// The person's letters on a soft disc, filling its box.
class LetterDisc extends StatelessWidget {
  const LetterDisc(this.initials, {super.key});
  final String initials;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: AppColors.dark ? AppColors.raised : AppColors.primaryContainer, shape: BoxShape.circle),
        child: FractionallySizedBox(
          widthFactor: 0.62,
          heightFactor: 0.5,
          child: FittedBox(
            child: Text(initials,
                style: AppText.headline.copyWith(fontSize: 52, height: 1.1, letterSpacing: -2, fontWeight: FontWeight.w800, color: AppColors.dark ? AppColors.textSecondary : AppColors.primaryLight)),
          ),
        ),
      );
}

/// A round photo, or the letters until there is one, filling its box.
class FaceDisc extends StatelessWidget {
  const FaceDisc({super.key, required this.photo, required this.initials});
  final Uint8List? photo;
  final String initials;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: photo == null
            ? LetterDisc(initials)
            : ClipOval(child: SizedBox.expand(child: Image.memory(photo!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium))),
      );
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter(this.s, this.scale) : super(repaint: Listenable.merge([s._draw, s._window, s._k, s._tick, s._bead]));
  final PortraitViewState s;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate((size.width - 390 * scale) / 2, 0);
    canvas.scale(scale);
    canvas.translate(0, -PortraitPath.top);
    final p = PortraitPath.at(LineKit.io(s._k.value));
    final ink = LineKit.stroke(15), draw = LineKit.io(s._draw.value), g = LineKit.io(s._window.value);
    if (draw < 1) {
      p.line.draw(canvas, ink, draw);
      return;
    }
    final a = p.from * (1 - g), b = LineKit.mix(p.to, p.line.length, g);
    canvas.drawPath(g >= 1 ? p.line.path : p.line.cut(a, b), ink);
    final z = s._bead.value * 6 * 300;
    if (s._bead.isAnimating && g >= 1 && z > 8 && z < p.line.length - 34) canvas.drawPath(p.line.cut(z, z + 26), LineKit.stroke(4, AppColors.onFill));
    final end = LineKit.seg(g, 0.85, 1), t = s._tick.value;
    if (end <= 0) return;
    canvas.translate(346, 604);
    canvas.scale(end * (1 + 0.2 * math.sin(t * math.pi)));
    canvas.drawCircle(Offset.zero, 13, Paint()..color = t > 0.1 ? AppColors.fill : AppColors.notch);
    canvas.drawCircle(Offset.zero, 13, LineKit.stroke(6));
    if (t > 0) LinePath.svg('M-5.5 0l4 4.5l7.2 -8.2').draw(canvas, LineKit.stroke(3.6, AppColors.onFill), t);
  }

  @override
  bool shouldRepaint(_PortraitPainter old) => true;
}

/// Camera (filled) and Gallery (outline), side by side at the bottom of the photo pages.
class CameraGallery extends StatelessWidget {
  const CameraGallery({super.key, required this.onCamera, required this.onGallery});
  final VoidCallback? onCamera;
  final VoidCallback? onGallery;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: onCamera, icon: const Icon(Icons.photo_camera_outlined, size: 22), label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Camera'))),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), side: BorderSide(color: AppColors.accent, width: 2)),
              onPressed: onGallery, icon: const Icon(Icons.image_outlined, size: 22), label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Gallery'))),
        ),
      ]);
}

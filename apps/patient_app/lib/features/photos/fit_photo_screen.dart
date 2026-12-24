import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors/app_exception.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/line_header.dart';
import 'photo_tools.dart';
import 'portrait.dart';

/// What the fit screen gives back (null when the person just closes it).
sealed class FitResult {
  const FitResult();
}

/// The framed photo, small and ready to store.
class FitUse extends FitResult {
  const FitUse(this.jpeg);
  final Uint8List jpeg;
}

/// "Choose again": go back to the camera or the gallery.
class FitRetake extends FitResult {
  const FitRetake();
}

/// Fit your photo (board P17, D-109): the picture fills the ring; drag to move, pinch or pull the knob on the line to
/// zoom. A grid and the rest of the picture show only while a finger is down. The square round the ring is what gets saved.
///
/// With [onSave] the photo is saved from here (the screen waits, and stays if saving fails);
/// without it the framed photo is handed back (first sign-up, before the profile exists).
class FitPhotoScreen extends StatefulWidget {
  const FitPhotoScreen({super.key, required this.photo, required this.name, this.onSave});
  final PreparedPhoto photo;
  final String name;
  final Future<void> Function(Uint8List jpeg)? onSave;

  @override
  State<FitPhotoScreen> createState() => _FitPhotoScreenState();
}

class _FitPhotoScreenState extends State<FitPhotoScreen> with TickerProviderStateMixin {
  static const _maxZoom = 5.0;

  /// The page as drawn: from the header to under the zoom line.
  static const _height = 632 - PortraitPath.top;

  /// The picture drops into the ring, the ring closes round it, the line runs out to the header and the knob.
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  /// The tools go and the line pulls back into the ring.
  late final _close = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  late final _held = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));

  double _zoom = 1;
  Offset _shift = Offset.zero;
  double _zoom0 = 1;
  Offset _shift0 = Offset.zero;
  Offset _focal0 = Offset.zero;
  bool _busy = false;
  double _view = 230;
  int _quarter = 0;

  /// The picture being framed: the original, or turned by quarters.
  late PreparedPhoto _photo = widget.photo;
  bool _turning = false, _on = false;

  double get _base => _view / math.min(_photo.width, _photo.height);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) return;
    _on = true;
    Motion.reduced(context) ? _open.value = 1 : _open.forward();
  }

  @override
  void dispose() {
    for (final c in [_open, _close, _spin, _held]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The picture must always cover the ring: no empty edge.
  Offset _clamp(Offset s, double zoom) {
    final scale = _base * zoom;
    final maxX = math.max(0.0, (_photo.width * scale - _view) / 2);
    final maxY = math.max(0.0, (_photo.height * scale - _view) / 2);
    return Offset(s.dx.clamp(-maxX, maxX), s.dy.clamp(-maxY, maxY));
  }

  void _setZoom(double zoom) => setState(() {
        _zoom = zoom.clamp(1.0, _maxZoom);
        _shift = _clamp(_shift, _zoom);
      });

  /// Turn the picture a quarter; the framing starts again from the middle.
  Future<void> _turn({required bool clockwise}) async {
    if (_busy || _turning) return;
    setState(() {
      _turning = true;
      _quarter = clockwise ? 1 : -1;
    });
    try {
      final turned = turnQuarter(_photo, clockwise: clockwise);
      if (!Motion.reduced(context)) await _spin.forward(from: 0).orCancel.catchError((_) {});
      final done = await turned;
      if (!mounted) return;
      await precacheImage(MemoryImage(done.bytes), context);
      if (mounted) {
        setState(() {
          _photo = done;
          _zoom = 1;
          _shift = Offset.zero;
        });
      }
    } catch (_) {
      if (mounted) showSnack(context, 'Could not turn the photo. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _turning = false;
          _quarter = 0;
        });
        _spin.value = 0;
      }
    }
  }

  /// Back to the photo as it was picked, fully in the ring.
  void _reset() => setState(() {
        _photo = widget.photo;
        _zoom = 1;
        _shift = Offset.zero;
      });

  Future<void> _use() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final area = visibleArea(width: _photo.width, height: _photo.height, view: _view, zoom: _zoom, shift: _shift);
      final jpeg = await cropToJpeg(_photo.bytes, area);
      await widget.onSave?.call(jpeg);
      if (!mounted) return;
      if (!Motion.reduced(context)) await _close.forward().orCancel.catchError((_) {});
      if (mounted) Navigator.pop(context, FitUse(jpeg));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, e is AppException ? e.message : 'Could not use this photo. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: kStatusBarLight,
          child: Scaffold(
            backgroundColor: AppColors.page,
            body: Column(children: [
              LineHeader(title: 'Fit your photo', subtitle: widget.name, onBack: _busy ? () {} : () => Navigator.pop(context)),
              Expanded(child: ClipRect(child: LayoutBuilder(builder: (context, box) => _stage(box.biggest)))),
              _fading(
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                  child: Row(children: [
                    Expanded(flex: 11, child: _ToolPill(icon: Icons.rotate_left_rounded, label: 'Turn left', onTap: _busy || _turning ? null : () => _turn(clockwise: false))),
                    const SizedBox(width: 6),
                    Expanded(flex: 12, child: _ToolPill(icon: Icons.rotate_right_rounded, label: 'Turn right', onTap: _busy || _turning ? null : () => _turn(clockwise: true))),
                    const SizedBox(width: 6),
                    Expanded(flex: 10, child: _ToolPill(icon: Icons.restart_alt_rounded, label: 'Reset', onTap: _busy || _turning ? null : _reset)),
                  ]),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(24, Gap.xl, 24, bottomClearance(context, Gap.xl)),
                child: _fading(
                  Row(children: [
                    Expanded(
                      flex: 7,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), padding: const EdgeInsets.symmetric(horizontal: 10), side: BorderSide(color: AppColors.accent, width: 2)),
                        onPressed: _busy ? () {} : () => Navigator.pop(context, const FitRetake()),
                        child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Choose again')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 10,
                      child: FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                        onPressed: _busy ? () {} : (_turning ? null : _use),
                        child: _busy ? const BusyLabel('Saving…') : const Text('Use photo'),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      );

  Widget _fading(Widget child) => AnimatedBuilder(
        animation: Listenable.merge([_open, _close]),
        child: child,
        builder: (context, child) => Opacity(opacity: LineKit.seg(_open.value, 0.75, 1) * (1 - LineKit.seg(_close.value, 0, 0.4)), child: child),
      );

  Widget _stage(Size size) {
    final s = math.min(size.width / 390, size.height / _height), left = (size.width - 390 * s) / 2;
    Offset at(double x, double y) => Offset(left + x * s, (y - PortraitPath.top) * s);
    _view = 230 * s;
    final ring = at(195, 306);
    // The knob moves between these; the finger gets 48 dp.
    final track = Rect.fromLTRB(at(99, 0).dx, at(0, 604).dy - 24, at(298, 0).dx, at(0, 604).dy + 24);
    final knob = track.left + 14 + (track.width - 28) * (_zoom - 1) / (_maxZoom - 1);
    final locked = _busy || _turning;

    Widget picture() => AnimatedBuilder(
          animation: Listenable.merge([_spin, _open]),
          builder: (context, _) {
            final p = LineKit.io(_spin.value), zoom = LineKit.mix(_zoom, 1, p), scale = _base * zoom;
            final drop = LineKit.out(LineKit.seg(_open.value, 0, 0.35));
            return OverflowBox(
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Transform.translate(
                offset: _shift * (1 - p) + Offset(0, 60 * (1 - drop)),
                child: Transform.rotate(
                  angle: _quarter * p * math.pi / 2,
                  child: Transform.scale(
                    scale: LineKit.mix(0.7, 1, drop),
                    child: Image.memory(_photo.bytes, width: _photo.width * scale, height: _photo.height * scale, fit: BoxFit.fill, gaplessPlayback: true),
                  ),
                ),
              ),
            );
          },
        );

    return Stack(children: [
      // The rest of the picture, faint, while a finger is down.
      Positioned.fromRect(
        rect: Rect.fromLTRB(0, 0, size.width, at(0, 472).dy),
        child: ExcludeSemantics(
          child: FadeTransition(
            opacity: Tween(begin: 0.0, end: 0.3).animate(_held),
            child: ClipRect(
              child: Stack(clipBehavior: Clip.none, children: [Positioned.fromRect(rect: Rect.fromCircle(center: ring, radius: _view / 2), child: picture())]),
            ),
          ),
        ),
      ),
      Positioned.fromRect(
        rect: Rect.fromCircle(center: ring, radius: _view / 2),
        child: AnimatedBuilder(
          animation: _open,
          child: ClipOval(child: Stack(fit: StackFit.expand, children: [picture(), FadeTransition(opacity: _held, child: const CustomPaint(painter: _GridPainter()))])),
          builder: (context, child) => Opacity(opacity: LineKit.seg(_open.value, 0, 0.2), child: child),
        ),
      ),
      Positioned.fill(
        child: CustomPaint(painter: _LinePainter(open: _open, close: _close, scale: s, knob: (knob - left) / s)),
      ),
      Positioned.fromRect(
        rect: Rect.fromLTRB(0, 0, size.width, at(0, 480).dy),
        child: Semantics(
          label: 'Your photo. Pinch to zoom, drag to move.',
          slider: true,
          value: '${(_zoom * 100).round()} percent',
          increasedValue: '${((_zoom + 0.25).clamp(1.0, _maxZoom) * 100).round()} percent',
          decreasedValue: '${((_zoom - 0.25).clamp(1.0, _maxZoom) * 100).round()} percent',
          onIncrease: () => _setZoom(_zoom + 0.25),
          onDecrease: () => _setZoom(_zoom - 0.25),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: locked
                ? null
                : (d) {
                    _held.forward();
                    _zoom0 = _zoom;
                    _shift0 = _shift;
                    _focal0 = d.focalPoint;
                  },
            onScaleUpdate: locked
                ? null
                : (d) => setState(() {
                      _zoom = (_zoom0 * d.scale).clamp(1.0, _maxZoom);
                      _shift = _clamp(_shift0 + (d.focalPoint - _focal0), _zoom);
                    }),
            onScaleEnd: (_) => _held.reverse(),
          ),
        ),
      ),
      Positioned(
        left: 60,
        right: 60,
        top: at(0, 508).dy,
        child: _fading(Column(children: [
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Pinch to zoom, drag to move', style: AppText.labelMedium.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary))),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: _zoom > 1.02
                ? Text('${_zoom.toStringAsFixed(1)}x', style: AppText.labelMedium.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.accent))
                : Text('Only your family sees this photo', style: AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.textSecondary)),
          ),
        ])),
      ),
      Positioned.fromRect(
        rect: track,
        child: _fading(
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 0.1,
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
              disabledActiveTrackColor: Colors.transparent,
              disabledInactiveTrackColor: Colors.transparent,
              overlayShape: SliderComponentShape.noOverlay,
              thumbShape: const _KnobShape(),
            ),
            child: Semantics(
              label: 'Zoom',
              child: Slider(value: _zoom, min: 1, max: _maxZoom, onChanged: locked ? null : _setZoom),
            ),
          ),
        ),
      ),
      for (final (x, icon, label, step) in [(76.0, Icons.remove_rounded, 'Zoom out', -0.5), (318.0, Icons.add_rounded, 'Zoom in', 0.5)])
        Positioned(
          left: at(x, 0).dx - 24,
          top: at(0, 604).dy - 24,
          child: _fading(IconButton(
            tooltip: label,
            onPressed: locked ? null : () => _setZoom(_zoom + step),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(icon, size: 20, color: AppColors.accent),
          )),
        ),
    ]);
  }
}

/// The line: from the header on the right, round the ring, and on the left down to the knob. Solid up to the knob.
class _LinePainter extends CustomPainter {
  _LinePainter({required this.open, required this.close, required this.scale, required this.knob}) : super(repaint: Listenable.merge([open, close]));
  final Animation<double> open, close;
  final double scale, knob;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate((size.width - 390 * scale) / 2, 0);
    canvas.scale(scale);
    canvas.translate(0, -PortraitPath.top);
    final seg = LineKit.seg, o = open.value;
    final tools = seg(o, 0.75, 1) * (1 - seg(close.value, 0, 0.4));
    final empty = AppColors.dark ? AppColors.borderStrong : AppColors.border, page = AppColors.notch;
    if (tools > 0) {
      for (final (w, c) in [(16.0, empty), (11.0, page)]) {
        canvas.drawLine(const Offset(104, 604), const Offset(300, 604), LineKit.stroke(w, c.withValues(alpha: c.a * tools)));
      }
    }
    final p = PortraitPath.at(1, knob: 390 - knob);
    final g = LineKit.io(seg(o, 0.6, 1)) * (1 - LineKit.io(close.value));
    canvas.save();
    canvas.translate(390, 0);
    canvas.scale(-1, 1);
    if (o < 0.6) {
      final r = LineKit.io(seg(o, 0.28, 0.6));
      if (r > 0) canvas.drawPath(p.line.cut(p.from, LineKit.mix(p.from, p.to, r)), LineKit.stroke(15));
    } else {
      canvas.drawPath(p.line.cut(p.from * (1 - g), LineKit.mix(p.to, p.line.length, g)), LineKit.stroke(15));
    }
    canvas.restore();
    if (tools > 0) {
      for (final (x, c) in [(76.0, LineKit.color), (318.0, empty)]) {
        canvas.drawCircle(Offset(x, 604), 17, Paint()..color = page.withValues(alpha: page.a * tools));
        canvas.drawCircle(Offset(x, 604), 17, LineKit.stroke(5, c.withValues(alpha: tools)));
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.knob != knob || old.scale != scale;
}

class _KnobShape extends SliderComponentShape {
  const _KnobShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size.square(28);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    context.canvas
      ..drawCircle(center, 14, Paint()..color = AppColors.notch)
      ..drawCircle(center, 14, LineKit.stroke(7));
  }
}

/// Thirds, like a camera's grid.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = LineKit.stroke(1.5, Colors.white.withValues(alpha: 0.8));
    for (final p in [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(size.width * p, 0), Offset(size.width * p, size.height), line);
      canvas.drawLine(Offset(0, size.height * p), Offset(size.width, size.height * p), line);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => false;
}

/// Turn left, Turn right, Reset: a pill with an icon and a word.
class _ToolPill extends StatelessWidget {
  const _ToolPill({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: AppColors.raised,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 19, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Text(label, style: AppText.labelMedium.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

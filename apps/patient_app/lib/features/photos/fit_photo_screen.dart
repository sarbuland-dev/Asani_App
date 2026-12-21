import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import 'photo_tools.dart';

/// What the fit screen gives back (null when the person just closes it).
sealed class FitResult {
  const FitResult();
}

/// The framed photo, small and ready to store.
class FitUse extends FitResult {
  const FitUse(this.jpeg);
  final Uint8List jpeg;
}

/// "Retake": go back to the camera or the gallery.
class FitRetake extends FitResult {
  const FitRetake();
}

/// Fit your photo (board P17, step 2): the picture sits in a polaroid; pinch to zoom, drag to move.
/// The circle shows where a face goes. The whole square is what gets saved.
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

class _FitPhotoScreenState extends State<FitPhotoScreen> {
  static const _maxZoom = 5.0;

  double _zoom = 1;
  Offset _shift = Offset.zero;
  double _zoom0 = 1;
  Offset _shift0 = Offset.zero;
  Offset _focal0 = Offset.zero;
  bool _busy = false;
  double _view = 286;

  /// The picture being framed: the original, or turned by quarters.
  late PreparedPhoto _photo = widget.photo;
  bool _turning = false;

  double get _base => _view / math.min(_photo.width, _photo.height);

  /// The picture must always cover the square: no empty edge.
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
    setState(() => _turning = true);
    try {
      final turned = await turnQuarter(_photo, clockwise: clockwise);
      if (mounted) {
        setState(() {
          _photo = turned;
          _zoom = 1;
          _shift = Offset.zero;
        });
      }
    } catch (_) {
      if (mounted) showSnack(context, 'Could not turn the photo. Please try again.');
    } finally {
      if (mounted) setState(() => _turning = false);
    }
  }

  /// Back to the photo as it was picked, fully in the frame.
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
      if (mounted) Navigator.pop(context, FitUse(jpeg));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, e is AppException ? e.message : 'Could not use this photo. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final first = widget.name.trim().split(RegExp(r'\s+')).first;
    return Scaffold(
      backgroundColor: const Color(0xFF141B19),
      body: Stack(fit: StackFit.expand, children: [
        // A soft, blurred copy of the picture behind everything.
        ExcludeSemantics(
          child: Opacity(
            opacity: 0.35,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
              child: Transform.scale(scale: 1.3, child: Image.memory(photo.bytes, fit: BoxFit.cover)),
            ),
          ),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(children: [
                _GlassButton(icon: Icons.close_rounded, label: 'Close', onTap: _busy ? null : () => Navigator.pop(context)),
                Expanded(
                  child: Text('Fit your photo',
                      textAlign: TextAlign.center, style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 48),
              ]),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                // 64 px of polaroid border and name, and a little air; short phones get a smaller frame.
                _view = math.max(120.0, math.min(286.0, math.min(box.maxWidth - 80, box.maxHeight - 64 - 24)));
                final scale = _base * _zoom;
                return Center(
                  child: Transform.rotate(
                    angle: -2 * math.pi / 180,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 52),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 36, offset: Offset(0, 18))],
                      ),
                      child: Stack(clipBehavior: Clip.none, children: [
                        Semantics(
                          label: 'Your photo. Pinch to zoom, drag to move.',
                          slider: true,
                          value: '${(_zoom * 100).round()} percent',
                          increasedValue: '${((_zoom + 0.25).clamp(1.0, _maxZoom) * 100).round()} percent',
                          decreasedValue: '${((_zoom - 0.25).clamp(1.0, _maxZoom) * 100).round()} percent',
                          onIncrease: () => _setZoom(_zoom + 0.25),
                          onDecrease: () => _setZoom(_zoom - 0.25),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onScaleStart: (d) {
                              _zoom0 = _zoom;
                              _shift0 = _shift;
                              _focal0 = d.focalPoint;
                            },
                            onScaleUpdate: (d) => setState(() {
                              _zoom = (_zoom0 * d.scale).clamp(1.0, _maxZoom);
                              _shift = _clamp(_shift0 + (d.focalPoint - _focal0), _zoom);
                            }),
                            child: SizedBox.square(
                              dimension: _view,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: Stack(fit: StackFit.expand, children: [
                                  OverflowBox(
                                    maxWidth: double.infinity,
                                    maxHeight: double.infinity,
                                    child: Transform.translate(
                                      offset: _shift,
                                      child: Image.memory(photo.bytes,
                                          width: photo.width * scale, height: photo.height * scale, fit: BoxFit.fill, gaplessPlayback: true),
                                    ),
                                  ),
                                  // Dim everything outside the circle, then the white ring.
                                  IgnorePointer(
                                    child: CustomPaint(painter: _GuidePainter(_view)),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: -40,
                          child: Center(
                            child: Text(widget.name, style: AppText.titleMedium.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              }),
            ),
            Text('Pinch to zoom · drag to move', style: AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.onPrimaryMuted)),
            // More ways to fit it: a zoom slider, turn the picture, start again.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Row(children: [
                _RoundTool(icon: Icons.remove_rounded, label: 'Zoom out', onTap: _busy ? null : () => _setZoom(_zoom - 0.5)),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppColors.raised,
                      inactiveTrackColor: AppColors.cream.withValues(alpha: 0.25),
                      thumbColor: AppColors.raised,
                      overlayColor: AppColors.cream.withValues(alpha: 0.16),
                    ),
                    child: Semantics(
                      label: 'Zoom',
                      child: Slider(value: _zoom, min: 1, max: _maxZoom, onChanged: _busy ? null : _setZoom),
                    ),
                  ),
                ),
                _RoundTool(icon: Icons.add_rounded, label: 'Zoom in', onTap: _busy ? null : () => _setZoom(_zoom + 0.5)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: Row(children: [
                Expanded(child: _ToolPill(icon: Icons.rotate_left_rounded, label: 'Turn left', onTap: _busy || _turning ? null : () => _turn(clockwise: false))),
                const SizedBox(width: 8),
                Expanded(child: _ToolPill(icon: Icons.rotate_right_rounded, label: 'Turn right', onTap: _busy || _turning ? null : () => _turn(clockwise: true))),
                const SizedBox(width: 8),
                Expanded(child: _ToolPill(icon: Icons.restart_alt_rounded, label: 'Reset', onTap: _busy || _turning ? null : _reset)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Row(children: [
                Expanded(
                  child: _GlassTextButton(label: 'Retake', onTap: _busy ? null : () => Navigator.pop(context, const FitRetake())),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.raised, foregroundColor: AppColors.primary, minimumSize: const Size.fromHeight(54)),
                    onPressed: _busy ? null : _use,
                    child: _busy
                        ? const ButtonSpinner()
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.check_rounded, size: 20),
                            const SizedBox(width: 8),
                            Text(first.isEmpty ? 'Use photo' : 'Use photo'),
                          ]),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// The dimmed outside and the white ring of the face guide (board: ring 236 px in a 286 px square).
class _GuidePainter extends CustomPainter {
  _GuidePainter(this.view);
  final double view;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = view * 236 / 286 / 2;
    final dim = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: radius))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(dim, Paint()..color = const Color(0x8C141B19));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.view != view;
}

/// A small round − or + beside the zoom slider.
class _RoundTool extends StatelessWidget {
  const _RoundTool({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onTap,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Icon(icon, color: onTap == null ? AppColors.onPrimaryMuted : AppColors.onPrimary),
      );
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Material(
            color: AppColors.cream.withValues(alpha: onTap == null ? 0.06 : 0.14),
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 48,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 20, color: onTap == null ? AppColors.onPrimaryMuted : AppColors.onPrimary),
                    const SizedBox(width: 6),
                    Text(label, style: AppText.labelMedium.copyWith(color: onTap == null ? AppColors.onPrimaryMuted : AppColors.onPrimary, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: ClipOval(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Material(
              color: AppColors.cream.withValues(alpha: 0.14),
              child: InkWell(onTap: onTap, child: SizedBox.square(dimension: 48, child: Icon(icon, color: AppColors.onPrimary, size: 24))),
            ),
          ),
        ),
      );
}

class _GlassTextButton extends StatelessWidget {
  const _GlassTextButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Material(
            color: AppColors.cream.withValues(alpha: 0.14),
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 54,
                child: Center(child: Text(label, style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w600, fontSize: 15))),
              ),
            ),
          ),
        ),
      );
}

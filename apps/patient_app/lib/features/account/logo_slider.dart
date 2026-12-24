import 'dart:async';
import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/appearance.dart';
import '../../core/theme/logo_slider_painter.dart';

/// Board P18: the logo slider of the Appearance row (D-106, D-109). Drag the logo right for dark, left for light. A
/// tap only gives a small wiggle. Past halfway the knob snaps over, then a line leaves it and paints the page in the new
/// theme ([AppearanceHost]). With "Remove animations" on, the theme changes at once.
class LogoSlider extends ConsumerStatefulWidget {
  const LogoSlider({super.key});

  static const width = 92.0;

  @override
  ConsumerState<LogoSlider> createState() => _LogoSliderState();
}

class _LogoSliderState extends ConsumerState<LogoSlider> with SingleTickerProviderStateMixin {
  /// 0 = light, 1 = dark.
  late final AnimationController _q =
      AnimationController(vsync: this, value: ref.read(appDarkProvider) ? 1 : 0, duration: const Duration(milliseconds: 320));
  final _track = GlobalKey();
  bool _dragging = false;
  bool _changing = false;
  double _moved = 0;
  bool _fromDark = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _settle(bool dark) =>
      _q.animateTo(dark ? 1 : 0, duration: Motion.reduced(context) ? Duration.zero : null, curve: Curves.easeOutCubic).orCancel.catchError((_) {});

  bool get _busy => _changing || (appearanceHostKey.currentState?.painting ?? false);

  /// The knob snaps over first; then the line leaves it and paints the page.
  Future<void> _change(bool dark, {bool line = true}) async {
    _changing = true;
    await _settle(dark);
    _changing = false;
    if (!mounted) return;
    final box = _track.currentContext?.findRenderObject() as RenderBox?;
    final target = dark ? Appearance.dark : Appearance.light, host = appearanceHostKey.currentState;
    if (host == null) return ref.read(appearanceProvider.notifier).set(target);
    host.change(target, slider: line && box != null ? box.localToGlobal(Offset.zero) & box.size : null);
  }

  Future<void> _wiggle() async {
    if (_dragging || _busy || Motion.reduced(context)) return;
    final dark = ref.read(appDarkProvider);
    try {
      for (final d in const [.10, 0.0, .05, 0.0]) {
        await _q.animateTo(dark ? 1 - d : d, duration: const Duration(milliseconds: 90), curve: Curves.easeInOut).orCancel;
      }
    } on TickerCanceled {
      // Dragged or closed meanwhile.
    }
  }

  void _start(DragStartDetails _) {
    if (_busy) return;
    _q.stop();
    _fromDark = ref.read(appDarkProvider);
    _moved = 0;
    _dragging = true;
  }

  void _update(DragUpdateDetails d) {
    if (!_dragging) return;
    _moved += d.delta.dx * (_fromDark ? -1 : 1);
    final p = (_moved / (LogoSlider.width * logoSliderTravel)).clamp(0.0, 1.0);
    _q.value = _fromDark ? 1 - p : p;
  }

  void _end() {
    if (!_dragging) return;
    _dragging = false;
    if (_fromDark ? _q.value <= .5 : _q.value >= .5) {
      HapticFeedback.lightImpact();
      unawaited(_change(!_fromDark));
    } else {
      unawaited(_settle(_fromDark));
    }
  }

  @override
  Widget build(BuildContext context) {
    // The saved choice can arrive after this row is built.
    ref.listen(appDarkProvider, (_, dark) {
      if (!_dragging) unawaited(_settle(dark));
    });
    final dark = AppColors.dark;
    void toggle() {
      if (!_busy) unawaited(_change(!dark, line: false));
    }

    return Semantics(
      container: true,
      label: 'Dark appearance',
      toggled: dark,
      onTap: toggle, // screen readers can't drag
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: _wiggle,
        onHorizontalDragStart: _start,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: (_) => _end(),
        onHorizontalDragCancel: _end,
        child: SizedBox(
          height: math.max(kMinTap, LogoSlider.width / logoSliderAspect),
          child: Center(
            widthFactor: 1,
            child: RepaintBoundary(
              child: CustomPaint(
                key: _track,
                size: const Size(LogoSlider.width, LogoSlider.width / logoSliderAspect),
                painter: LogoSliderPainter(_q),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

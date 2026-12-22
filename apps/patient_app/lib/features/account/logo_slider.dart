import 'dart:async';
import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/appearance.dart';
import '../../core/theme/logo_slider_painter.dart';

/// Board P18: the logo slider of the Appearance row (D-106). Drag the logo right for dark, left for light. A tap only
/// gives a small wiggle. Dragging tears the screen like a paper token ([AppearanceHost]); past halfway the theme
/// changes. With "Remove animations" on, the theme changes at once.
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
  bool _torn = false;
  double _moved = 0;
  bool _fromDark = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _settle(bool dark) => unawaited(_q
      .animateTo(dark ? 1 : 0, duration: Motion.reduced(context) ? Duration.zero : null, curve: Curves.easeOutCubic)
      .orCancel
      .catchError((_) {}));

  Future<void> _wiggle() async {
    if (_dragging || Motion.reduced(context)) return;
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
    final box = _track.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || (appearanceHostKey.currentState?.tearing ?? false)) return;
    _q.stop();
    _fromDark = ref.read(appDarkProvider);
    _moved = 0;
    _dragging = true;
    _torn = !Motion.reduced(context) &&
        (appearanceHostKey.currentState?.begin(box.localToGlobal(Offset.zero) & box.size) ?? false);
  }

  void _update(DragUpdateDetails d) {
    if (!_dragging) return;
    _moved += d.delta.dx * (_fromDark ? -1 : 1);
    final p = (_moved / (LogoSlider.width * logoSliderTravel)).clamp(0.0, 1.0);
    _q.value = _fromDark ? 1 - p : p;
    if (_torn) appearanceHostKey.currentState?.drag(p);
  }

  void _end() {
    if (!_dragging) return;
    _dragging = false;
    final past = _fromDark ? _q.value <= .5 : _q.value >= .5;
    if (past) HapticFeedback.lightImpact();
    if (_torn) {
      appearanceHostKey.currentState?.release();
    } else if (past) {
      changeAppearance(ref, _fromDark ? Appearance.light : Appearance.dark);
    }
    _settle(past ? !_fromDark : _fromDark);
  }

  @override
  Widget build(BuildContext context) {
    // The saved choice can arrive after this row is built.
    ref.listen(appDarkProvider, (_, dark) {
      if (!_dragging && !(appearanceHostKey.currentState?.tearing ?? false)) _settle(dark);
    });
    final dark = AppColors.dark;
    void toggle() {
      changeAppearance(ref, dark ? Appearance.light : Appearance.dark);
      _settle(!dark);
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

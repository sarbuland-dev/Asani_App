import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import '../router/line_page.dart';

/// A bottom sheet the line lifts up (board P11, D-109): the row that was pressed shrinks to a line, drops to the bottom,
/// comes up with the sheet and ends as its small handle. Opened without a press the sheet just comes up.
Future<T?> showLineSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool? showDragHandle,
  Color? backgroundColor,
  Clip? clipBehavior,
  ShapeBorder? shape,
}) {
  final origin = Motion.reduced(context) ? null : TapOrigin.take()?.rect;
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true, // above the floating nav bar
    isScrollControlled: true,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    clipBehavior: clipBehavior,
    shape: shape,
    sheetAnimationStyle: origin == null
        ? null
        : const AnimationStyle(
            duration: Duration(milliseconds: 800),
            reverseDuration: Duration(milliseconds: 320),
            curve: Interval(0.3, 0.85, curve: Curves.easeInOutCubic),
            reverseCurve: Curves.easeInCubic,
          ),
    builder: origin == null
        ? builder
        // The theme's own handle lies above the content; a drawn one is its first line.
        : (context) => _Lift(origin: origin, handle: showDragHandle == false ? 14 : -24, child: Builder(builder: builder)),
  );
}

class _Lift extends StatefulWidget {
  const _Lift({required this.origin, required this.handle, required this.child});
  final Rect origin;
  final double handle;
  final Widget child;

  @override
  State<_Lift> createState() => _LiftState();
}

class _LiftState extends State<_Lift> {
  OverlayEntry? _entry;
  Animation<double>? _open;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_open != null) return;
    final open = _open = ModalRoute.of(context)!.animation!;
    if (open.isCompleted) return;
    final entry = _entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: AnimatedBuilder(
          animation: open,
          builder: (_, _) => CustomPaint(painter: _LiftPainter(open.value, widget.origin, _top), child: const SizedBox.expand()),
        ),
      ),
    );
    open.addStatusListener(_status);
    final overlay = Overlay.of(context, rootOverlay: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_entry != null && mounted) overlay.insert(entry);
    });
  }

  /// Where the sheet's handle is; asked while painting, when the sheet has its place.
  double? _top() {
    final box = mounted ? context.findRenderObject() : null;
    return box is RenderBox && box.hasSize ? box.localToGlobal(Offset(0, widget.handle)).dy : null;
  }

  void _status(AnimationStatus s) {
    if (s != AnimationStatus.forward) _remove();
  }

  void _remove() {
    final entry = _entry;
    _entry = null;
    _open?.removeStatusListener(_status);
    if (entry == null) return;
    if (entry.mounted) entry.remove();
    entry.dispose();
  }

  @override
  void dispose() {
    _remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LiftPainter extends CustomPainter {
  const _LiftPainter(this.p, this.from, this.handle);
  final double p;
  final Rect from;
  final double? Function() handle;

  @override
  void paint(Canvas canvas, Size size) {
    const seg = LineKit.seg, mix = LineKit.mix;
    if (p < 0.16) {
      final s = LineKit.io(seg(p, 0, 0.16)), h = mix(from.height, 12, s);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: from.center, width: from.width, height: h), Radius.circular(mix(16, 6, s).clamp(0, h / 2))),
          Paint()..color = LineKit.color.withValues(alpha: seg(p, 0, 0.05)));
      return;
    }
    final down = LineKit.io(seg(p, 0.12, 0.34)), small = LineKit.io(seg(p, 0.6, 0.92)), bottom = size.height + 8;
    final top = handle();
    final y = p < 0.34 ? mix(from.center.dy, bottom, down) : (top == null ? bottom : top.clamp(0.0, bottom));
    final mid = size.width / 2;
    final a = mix(mix(from.left + 6, 30, down), mid - 16, small), b = mix(mix(from.right - 6, size.width - 30, down), mid + 16, small);
    canvas.drawLine(Offset(a, y), Offset(b, y), LineKit.stroke(mix(12, 4, small), LineKit.color.withValues(alpha: 1 - seg(p, 0.9, 1))));
  }

  @override
  bool shouldRepaint(_LiftPainter old) => true;
}

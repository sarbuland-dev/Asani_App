import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Where a person's ring stands on the screen.
class RingSpot {
  const RingSpot(this.center, this.radius, this.width);
  final Offset center;
  final double radius;
  final double width;

  static RingSpot? of(GlobalKey key, double width) {
    final box = key.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? RingSpot(box.localToGlobal(box.size.center(Offset.zero)), box.size.width / 2, width) : null;
  }

  static RingSpot lerp(RingSpot a, RingSpot b, double t) =>
      RingSpot(Offset.lerp(a.center, b.center, t)!, LineKit.mix(a.radius, b.radius, t), LineKit.mix(a.width, b.width, t));
}

/// A page that opens out of a ring of the page before (boards P13 and P17b): the ring with the [face] moves to its new
/// place ([target], the box of the ring on this page) while the page fades in around it. Back plays it in reverse.
class RingFlight extends StatelessWidget {
  const RingFlight({super.key, required this.from, required this.target, required this.width, required this.face, required this.child});

  /// Null (opened from a link or a notification): the page only fades in.
  final RingSpot? from;
  final GlobalKey target;
  final double width;
  final Widget face;
  final Widget child;

  static const enter = Duration(milliseconds: 650);
  static const leave = Duration(milliseconds: 480);

  @override
  Widget build(BuildContext context) {
    final page = PageBackdrop(child: child);
    final a = ModalRoute.of(context)?.animation;
    if (a == null || Motion.reduced(context)) return page;
    return AnimatedBuilder(
      animation: a,
      child: page,
      builder: (context, child) {
        final v = a.value;
        final to = v > 0 && v < 1 ? RingSpot.of(target, width) : null;
        final at = from == null || v >= 1 ? null : (to == null ? from! : RingSpot.lerp(from!, to, LineKit.io(LineKit.seg(v, 0.05, 1))));
        return Stack(fit: StackFit.expand, children: [
          Opacity(opacity: v >= 1 ? 1 : LineKit.seg(v, 0.1, 0.6), child: child),
          if (at != null)
            Positioned.fromRect(
              rect: Rect.fromCircle(center: at.center, radius: at.radius),
              child: IgnorePointer(child: Material(type: MaterialType.transparency, child: RingFace(width: at.width, face: face))),
            ),
        ]);
      },
    );
  }
}

/// The ring's place on the new page: empty until the flying one has landed.
class RingLanding extends StatelessWidget {
  const RingLanding({super.key, required this.from, required this.child});
  final RingSpot? from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final a = ModalRoute.of(context)?.animation;
    if (a == null || from == null || Motion.reduced(context)) return child;
    return AnimatedBuilder(animation: a, child: child, builder: (context, child) => Opacity(opacity: a.value > 0 && a.value < 1 ? 0 : 1, child: child));
  }
}

/// A face inside a thick ring; the ring's outer edge is the edge of the box.
class RingFace extends StatelessWidget {
  const RingFace({super.key, required this.width, required this.face});
  final double width;
  final Widget face;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
        child: Padding(padding: EdgeInsets.all(width), child: face),
      );
}

/// For the page a ring flies out of: [away] names the ring that is on the next page, so it is not drawn twice. It is back
/// as soon as this page is on top again.
mixin RingAway<T extends StatefulWidget> on State<T> {
  Object? away;
  GoRouter? _router;
  String _here = '';

  void flyTo(String path, {required Object who, required RingSpot? from}) {
    final router = GoRouter.of(context);
    _here = router.state.matchedLocation;
    _router?.routerDelegate.removeListener(_check);
    _router = router;
    if (away == null) AsaniPageTransitionsBuilder.hold++;
    setState(() => away = who);
    router.push(path, extra: from);
    router.routerDelegate.addListener(_check);
  }

  void _check() {
    if (_router?.state.matchedLocation != _here) return;
    _router?.routerDelegate.removeListener(_check);
    _router = null;
    Future<void>.delayed(mounted && Motion.reduced(context) ? Duration.zero : RingFlight.leave, () {
      if (!mounted || _router != null || away == null) return;
      AsaniPageTransitionsBuilder.hold--;
      setState(() => away = null);
    });
    if (mounted) ringBack();
  }

  /// The ring is on its way back.
  void ringBack() {}

  @override
  void dispose() {
    if (away != null) AsaniPageTransitionsBuilder.hold--;
    _router?.routerDelegate.removeListener(_check);
    super.dispose();
  }
}

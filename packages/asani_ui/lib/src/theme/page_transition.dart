import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'colors.dart';

/// How a page comes in (DESIGN.md §9, D-105).
enum PageEnter {
  /// The usual one: a rounded card slides in from the right over the old page.
  slide,

  /// Rises from the bottom, for something that was just made (the booked token).
  rise,

  /// Grows softly into place, for a new start (Home after login, login after the splash).
  settle,
}

/// Page transitions with depth (D-105, in place of the plain slide of board P11 / D-63): the new page slides in from
/// the right as a rounded card with a shadow, while the old page moves back, shrinks a little and dims. Back, or a
/// swipe from the left edge, plays it in reverse and follows the finger. With the phone's "Remove animations" on, the
/// page just appears.
class AsaniPageTransitionsBuilder extends CupertinoPageTransitionsBuilder {
  const AsaniPageTransitionsBuilder({this.enter = PageEnter.slide});
  final PageEnter enter;

  static const duration = Duration(milliseconds: 380);

  /// Above 0 the page below stands still: something of it is on its way into the new page (a person's ring, D-109).
  static int hold = 0;

  @override
  Duration get transitionDuration => duration;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 320);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final page = PageBackdrop(child: child);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return page;
    return _DepthTransition(
      enter: enter,
      animation: animation,
      secondary: secondaryAnimation,
      // While a finger drags the page back it must stay under the finger: no curve then.
      dragging: () => route.popGestureInProgress,
      // The framework's own edge-swipe detector, without its movement (both animations are at rest).
      child: super.buildTransitions<T>(route, context, kAlwaysCompleteAnimation, kAlwaysDismissedAnimation, page),
    );
  }

  /// The same movement for a page that is not a MaterialPage (go_router's CustomTransitionPage).
  /// Without [backdrop] the page below shows through until [child] covers it.
  static Widget build(
          PageEnter enter, BuildContext context, Animation<double> animation, Animation<double> secondary, Widget child,
          {bool backdrop = true}) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false
          ? PageBackdrop(child: child)
          : _DepthTransition(
              enter: enter, animation: animation, secondary: secondary, dragging: () => false, child: backdrop ? PageBackdrop(child: child) : child);
}

/// The colour behind a page: flat on light, the soft corner light of the board on dark (scaffolds are clear on dark).
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: AppColors.pageGlow ?? BoxDecoration(color: AppColors.background), child: child);
}

class _DepthTransition extends StatelessWidget {
  const _DepthTransition({
    required this.enter,
    required this.animation,
    required this.secondary,
    required this.dragging,
    required this.child,
  });
  final PageEnter enter;
  final Animation<double> animation;
  final Animation<double> secondary;
  final bool Function() dragging;
  final Widget child;

  static const _in = Curves.fastEaseInToSlowEaseOut;

  static double _ease(Animation<double> a, bool linear) {
    if (linear) return a.value;
    return a.status == AnimationStatus.reverse ? _in.flipped.transform(a.value) : _in.transform(a.value);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: Listenable.merge([animation, secondary]),
          child: child,
          builder: (context, child) {
            final linear = dragging();
            final t = _ease(animation, linear); // 0 = away, 1 = in place
            final s = AsaniPageTransitionsBuilder.hold > 0 ? 0.0 : _ease(secondary, false); // 1 = another page is on top
            final moving = t < 1 || s > 0;
            final (dx, dy, scale) = switch (enter) {
              PageEnter.slide => ((1 - t) * box.maxWidth, 0.0, 1.0),
              PageEnter.rise => (0.0, (1 - t) * box.maxHeight * 0.55, 0.96 + 0.04 * t),
              PageEnter.settle => (0.0, 0.0, 0.94 + 0.06 * t),
            };
            final corner = 30 * (1 - t) + 26 * s;
            Widget page = ClipRRect(
              clipBehavior: moving ? Clip.antiAlias : Clip.none,
              borderRadius: BorderRadius.circular(corner.clamp(0, 30)),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(color: s > 0 ? Color.fromRGBO(0, 18, 16, 0.34 * s) : null),
                child: child,
              ),
            );
            page = DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(corner.clamp(0, 30)),
                boxShadow: t < 1 && enter != PageEnter.settle
                    ? [BoxShadow(color: Color.fromRGBO(0, 26, 23, 0.30 * t), blurRadius: 32, offset: const Offset(-6, 0))]
                    : null,
              ),
              child: page,
            );
            return ColoredBox(
              // Seen round the edges of the page below while it moves back.
              color: s > 0 ? AppColors.primaryDeep : const Color(0x00000000),
              child: Opacity(
                opacity: enter == PageEnter.slide ? 1 : (t * 1.6).clamp(0.0, 1.0),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.translationValues(dx - s * box.maxWidth * 0.22, dy, 0)
                    ..scaleByDouble(scale - 0.06 * s, scale - 0.06 * s, 1, 1),
                  child: page,
                ),
              ),
            );
          },
        ),
      );
}

/// The same movement on every platform.
final asaniPageTransitions = PageTransitionsTheme(
  builders: {for (final p in TargetPlatform.values) p: const AsaniPageTransitionsBuilder()},
);

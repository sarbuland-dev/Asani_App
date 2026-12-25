import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../errors/app_exception.dart';
import '../widgets/error_state.dart';
import 'button_loader.dart';

/// Remembers which button or card was pressed last, and the green header behind it, so the next page's line can start
/// there (board P11, D-109). Wrapped once around the app.
class TapOrigin extends StatelessWidget {
  const TapOrigin({super.key, required this.child});
  final Widget child;

  static ({Pressed origin, DateTime at})? _last;

  /// The button pressed a moment ago; null when a page opens by itself (a notification, a link).
  static Pressed? take() {
    final last = _last;
    _last = null;
    if (last == null || DateTime.now().difference(last.at) > const Duration(milliseconds: 1500)) return null;
    return last.origin;
  }

  void _down(BuildContext context, PointerDownEvent e) {
    _last = null;
    ButtonProblem.hide();
    final root = context.findRenderObject();
    if (root is! RenderBox) return;
    final hit = BoxHitTestResult();
    root.hitTest(hit, position: root.globalToLocal(e.position));
    for (final entry in hit.path) {
      final box = entry.target;
      // The innermost Material that is a button or a card, not a page or a big panel.
      if (box is! MaterialInkController || box is! RenderBox) continue;
      final RenderBox ink = box;
      if (!ink.hasSize || ink.size.height > root.size.height * 0.5 || ink.size.height < 16) continue;
      RenderLoaderSpot? spot;
      void look(RenderObject o) => o is RenderLoaderSpot ? spot = o : o.visitChildren(look);
      look(ink);
      if (spot case final s?) {
        _last = (origin: Pressed(s.localToGlobal(Offset.zero) & s.size, Header.of(root), s.color, const ShapeBorderClipper(shape: StadiumBorder())), at: DateTime.now());
        return;
      }
      final (color, clipper) = _look(ink);
      _last = (origin: Pressed(ink.localToGlobal(Offset.zero) & ink.size, Header.of(root), color, clipper), at: DateTime.now());
      return;
    }
  }

  /// The colour and the shape of the button, from its Material. The clipper is handed on as it is: reading `shape` from a
  /// ShapeBorderClipper here throws NoSuchMethodError in the web release build (dart2js leaves that getter out).
  static (Color?, CustomClipper<Path>?) _look(RenderBox ink) {
    RenderObject? box = ink;
    for (var i = 0; i < 6 && box != null; i++, box = box.parent) {
      if (box is RenderPhysicalShape) return (box.color, box.clipper);
    }
    return (null, null);
  }

  @override
  Widget build(BuildContext context) => Listener(behavior: HitTestBehavior.translucent, onPointerDown: (e) => _down(context, e), child: child);
}

/// The button or card that was pressed.
class Pressed {
  const Pressed(this.rect, this.header, this.color, this.clipper);
  final Rect rect;
  final Header? header;
  final Color? color;
  final CustomClipper<Path>? clipper;
}

/// The green top of a page, as it stands on the screen.
class Header {
  const Header(this.height, this.radius);
  final double height, radius;

  static Header? of(RenderBox page) {
    if (!page.hasSize) return null;
    final hit = BoxHitTestResult();
    page.hitTest(hit, position: Offset(page.size.width / 2, 6));
    for (final entry in hit.path) {
      final box = entry.target;
      if (box is! RenderDecoratedBox || box.size.width < page.size.width * 0.9) continue;
      final look = box.decoration;
      if (look is! BoxDecoration || look.gradient != AppColors.headerGradient) continue;
      return Header(box.localToGlobal(Offset(0, box.size.height), ancestor: page).dy, look.borderRadius?.resolve(TextDirection.ltr).bottomLeft.x ?? 0);
    }
    return null;
  }
}

enum LineShape {
  /// Along the bottom of the box (a search field).
  under,

  /// Round the box.
  box,

  /// Round a circle in the box.
  ring,

  /// Into the box: the page's own line goes on from there.
  point,
}

/// Marks the shape of a page that the line becomes when the page opens (board P11). [way] is where the line turns before
/// it gets there: x, y, x, y… on a 390 × 844 screen, starting with the first x.
class LineEnd extends StatelessWidget {
  const LineEnd({super.key, required this.shape, required this.way, this.radius = 14, this.at, required this.child});
  final LineShape shape;
  final List<double> way;
  final double radius;

  /// For [LineShape.point]: the place, from the top left of [child].
  final Offset? at;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A page the line runs to. Opened without a press, it comes in like any other page (PageTransitionsTheme).
class LinePage<T> extends Page<T> {
  const LinePage({super.key, super.name, required this.child, this.ending});
  final Widget child;

  /// Another way out for this page (the ring of a new family member); null = the usual one.
  final Widget? Function(Animation<double> animation, Widget child)? ending;

  @override
  Route<T> createRoute(BuildContext context) => LineRoute<T>(this, MediaQuery.maybeDisableAnimationsOf(context) ?? false ? null : TapOrigin.take());
}

class LineRoute<T> extends PageRoute<T> with MaterialRouteTransitionMixin<T> {
  LineRoute(LinePage<T> page, this.origin) : super(settings: page);
  final Pressed? origin;

  static const enter = Duration(milliseconds: 1050), leave = Duration(milliseconds: 840);

  LinePage<T> get _page => settings as LinePage<T>;

  @override
  Widget buildContent(BuildContext context) => _page.child;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => origin == null ? super.transitionDuration : enter;

  @override
  Duration get reverseTransitionDuration => origin == null ? super.reverseTransitionDuration : leave;

  /// The page below keeps its own (still) transition instead of the platform's slide.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => origin == null ? super.delegatedTransition : null;

  /// The line waits in the pressed button until the page has its data (board P9); [_LineTransition] lets it go.
  @override
  TickerFuture didPush() {
    final pushed = super.didPush();
    if (origin != null) controller!.stop();
    return pushed;
  }

  void _go() {
    if (isActive) controller?.forward();
  }

  /// The page could not load: the button comes back and says why.
  void _fail(String reason) {
    final nav = navigator;
    if (nav == null || !isCurrent) return;
    nav.pop();
    ButtonProblem.show(nav.overlay!, origin!.rect, reason);
  }

  /// For [LineKit.whenOpen]: the page's own opening starts when the line arrives.
  static void whenOpen(BuildContext context, VoidCallback start) {
    final route = ModalRoute.of(context);
    // Not route.animation: while Hero widgets are measured, in the first frame, that one says "complete".
    final a = route is LineRoute && route.origin != null ? route.controller : null;
    bool there() => a == null || a.value >= 0.7;
    if (there()) return start();
    void check() {
      if (context.mounted && !there()) return;
      a?.removeListener(check);
      if (context.mounted) start();
    }

    a!.addListener(check);
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final other = _page.ending?.call(animation, child);
    if (other != null) return other;
    final origin = this.origin;
    if (origin == null) return super.buildTransitions(context, animation, secondaryAnimation, child);
    return AsaniPageTransitionsBuilder.build(
      PageEnter.slide,
      context,
      kAlwaysCompleteAnimation,
      secondaryAnimation,
      _LineTransition(
        animation: animation,
        origin: origin,
        onReady: _go,
        onFailed: isFirst ? null : _fail,
        // The framework's own swipe from the edge, without its movement.
        child: const CupertinoPageTransitionsBuilder().buildTransitions<T>(this, context, kAlwaysCompleteAnimation, kAlwaysDismissedAnimation, child),
      ),
      backdrop: false,
    );
  }
}

class _LineTransition extends StatefulWidget {
  const _LineTransition({required this.animation, required this.origin, required this.onReady, required this.onFailed, required this.child});
  final Animation<double> animation;
  final Pressed origin;
  final VoidCallback onReady;

  /// Null when there is no page to go back to.
  final void Function(String reason)? onFailed;
  final Widget child;

  @override
  State<_LineTransition> createState() => _LineTransitionState();
}

class _LineTransitionState extends State<_LineTransition> with SingleTickerProviderStateMixin {
  final _page = GlobalKey();
  bool _holding = false;
  ({LinePath path, double button, double shape})? _line;
  Header? _header;
  Element? _mark;

  static const _shownAfter = Duration(milliseconds: 150), _shownFor = Duration(milliseconds: 500), _tooLong = Duration(seconds: 15);
  late final Ticker _wait;
  bool _loader = false;

  /// While the page below is still on the screen: is the new page ready?
  void _check(Duration t) {
    final page = _page.currentContext;
    if (page == null) return;
    var loading = false;
    ErrorState? error;
    void visit(Element e) {
      if (loading) return;
      final w = e.widget;
      if (w is LoadingArea || w is LoadingScreen) {
        loading = true;
      } else {
        if (w is ErrorState) error ??= w;
        e.visitChildren(visit);
      }
    }

    page.visitChildElements(visit);
    final failed = widget.onFailed, problem = error;
    if (loading && t < _tooLong) {
      if (!_loader && t >= _shownAfter) setState(() => _loader = true);
      return;
    }
    if (_loader && t < _shownAfter + _shownFor) return; // no flicker
    _wait.stop();
    if (_loader) setState(() => _loader = false);
    if (failed != null && loading) {
      failed('This is taking longer than usual. Check your internet connection.');
    } else if (failed != null && problem != null) {
      problem.onRetry?.call(); // the next press loads again
      failed(problem.error == null ? 'Something went wrong. Please try again.' : AppException.messageOf(problem.error!));
    } else {
      widget.onReady();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_status);
    widget.animation.addListener(_find);
    _status(widget.animation.status);
    _wait = createTicker(_check)..start();
  }

  /// The page below stands still while the line is on its way.
  void _status(AnimationStatus s) {
    final moving = s == AnimationStatus.forward || s == AnimationStatus.reverse || (s == AnimationStatus.dismissed && !_holding && _line == null);
    if (moving == _holding) return;
    _holding = moving;
    AsaniPageTransitionsBuilder.hold += moving ? 1 : -1;
  }

  @override
  void dispose() {
    _wait.dispose();
    widget.animation.removeListener(_find);
    widget.animation.removeStatusListener(_status);
    if (_holding) AsaniPageTransitionsBuilder.hold--;
    super.dispose();
  }

  /// Finds the page's shape and lays the way to it. Tried until the line sets off: the page may still be loading.
  /// Then it follows the shape, which can still move a little while the page settles.
  /// Runs before the frame is built, so it reads the page as it was laid out last.
  void _find() {
    final box = _page.currentContext?.findRenderObject();
    if ((_line != null && _mark == null) || !mounted || box is! RenderBox || !box.hasSize) return;
    final size = box.size;
    void visit(Element e) {
      if (_mark != null) return;
      if (e.widget is LineEnd) {
        _mark = e;
      } else {
        e.visitChildren(visit);
      }
    }

    if (_mark?.mounted == false) _mark = null;
    if (_mark == null) _page.currentContext!.visitChildElements(visit);
    var target = _mark?.findRenderObject();
    if ((target is! RenderBox || !target.hasSize) && widget.animation.value < 0.16) return;
    _header = Header.of(box);

    final s = widget.origin.rect, y = s.center.dy, kx = size.width / 390, ky = size.height / 844;
    if (target is RenderBox && target.hasSize) {
      final y = target.localToGlobal(Offset.zero, ancestor: box).dy;
      if (y > size.height - 60 || y < -60) target = null;
    }
    if (target is! RenderBox || !target.hasSize) {
      _mark = null;
      // Still loading, or further down the page: the line goes to the middle.
      final mid = size.center(Offset.zero);
      final right = s.center.dx < mid.dx;
      final p = [Offset(right ? s.left + 6 : s.right - 6, y), Offset(right ? size.width - 30 : 30, y), Offset(right ? size.width - 30 : 30, mid.dy), mid];
      _line = (path: LinePath(LineKit.rounded(p, 28)), button: s.width - 12, shape: 0);
      return;
    }
    final end = _mark!.widget as LineEnd, r = target.localToGlobal(Offset.zero, ancestor: box) & target.size;
    final way = end.way;
    final first = way.first * kx, left = first > s.center.dx;
    final p = <Offset>[Offset(left ? s.left + 6 : s.right - 6, y)];
    var at = p.first;
    for (final (i, v) in way.indexed) {
      at = i.isEven ? Offset(v * kx, at.dy) : Offset(at.dx, v * ky);
      p.add(at);
    }
    final alongX = way.length.isEven; // the last turn was a y, so the line comes in along x and then y
    final (Offset entry, Path shape) = switch (end.shape) {
      LineShape.point => (r.topLeft + (end.at ?? Offset.zero), Path()),
      LineShape.under => (Offset(r.right - 2, r.bottom - 4), LineKit.rounded([Offset(r.right - 2, r.bottom - 4), Offset(r.left, r.bottom - 4)], 0)),
      _ => _round(r, end, at),
    };
    p.add(alongX ? Offset(entry.dx, at.dy) : Offset(at.dx, entry.dy));
    p.add(entry);
    final route = LineKit.rounded(_clean(p), 28), z = LinePath(shape).length;
    if (z > 0) route.extendWithPath(shape, Offset.zero);
    _line = (path: LinePath(route), button: s.width - 12, shape: z);
  }

  /// Without points on top of each other.
  static List<Offset> _clean(List<Offset> p) => [for (final (i, o) in p.indexed) if (i == 0 || (o - p[i - 1]).distance > 1) o];

  /// Round a box or a ring, starting at the side the line comes from.
  static (Offset, Path) _round(Rect r, LineEnd end, Offset from) {
    final ring = end.shape == LineShape.ring;
    final rect = ring ? Rect.fromCircle(center: r.center, radius: r.shortestSide / 2) : r;
    final whole = LinePath(ring ? (Path()..addOval(rect)) : (Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(end.radius)))));
    final near = end.way.length.isEven
        ? (from.dy > rect.center.dy ? rect.bottomCenter : rect.topCenter)
        : (from.dx > rect.center.dx ? rect.centerRight : rect.centerLeft);
    var best = 0.0, gap = double.infinity;
    for (var d = 0.0; d < whole.length; d += 2) {
      final g = (whole.at(d) - near).distance;
      if (g < gap) (gap, best) = (g, d);
    }
    final path = whole.cut(best, whole.length)..extendWithPath(whole.cut(0, best), Offset.zero);
    return (whole.at(best), path);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
          animation: widget.animation,
          child: KeyedSubtree(key: _page, child: RepaintBoundary(child: PageBackdrop(child: widget.child))),
          builder: (context, child) {
            final p = widget.animation.value;
            final a = widget.origin.header, b = _header ?? a;
            final g = LineKit.io(LineKit.seg(p, 0.2, 0.72));
            final top = a == null || b == null || p >= 1 ? null : Header(LineKit.mix(a.height, b.height, g), LineKit.mix(a.radius, b.radius, g));
            // Always the same three layers, so the page keeps its state.
            return Stack(fit: StackFit.expand, children: [
              if (p < 1) Opacity(opacity: LineKit.seg(p, 0.05, 0.35), child: const PageBackdrop(child: SizedBox.expand())) else const SizedBox.shrink(),
              if (top != null)
                Align(
                  alignment: Alignment.topCenter,
                  child: Opacity(opacity: LineKit.seg(p, 0, 0.12), child: Container(height: top.height, decoration: AppColors.headerBox(top.radius))),
                )
              else
                const SizedBox.shrink(),
              // Second presses wait; Back is allowed and turns it round.
              IgnorePointer(ignoring: p < 1, child: Opacity(opacity: LineKit.seg(p, 0.32, 0.68), child: child)),
              if (_loader)
                ButtonLoader(button: widget.origin)
              else if (p > 0 && p < 1)
                IgnorePointer(child: CustomPaint(painter: _LinePainter(p, widget.origin.rect, _line, top?.height ?? 0)))
              else
                const SizedBox.shrink(),
            ]);
          },
        );
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.p, this.button, this.line, this.header);
  final double p;
  final Rect button;
  final ({LinePath path, double button, double shape})? line;
  final double header;

  void _draw(Canvas canvas, Color color) {
    const seg = LineKit.seg;
    final line = this.line;
    if (p < 0.15 || line == null) {
      // The button shrinks to a line as wide as itself.
      final s = LineKit.io(seg(p, 0, 0.15)), h = LineKit.mix(button.height, 12, s);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: button.center, width: button.width, height: h), Radius.circular(LineKit.mix(math.min(16, h / 2), 6, s))),
          Paint()..color = color.withValues(alpha: seg(p, 0, 0.05)));
      return;
    }
    double sine(double v) => (1 - math.cos(v * math.pi)) / 2;
    final head = LineKit.mix(line.button, line.path.length, sine(seg(p, 0.15, 0.75)));
    final tail = LineKit.mix(0, line.path.length - line.shape, sine(seg(p, 0.25, 0.9)));
    if (head - tail < 0.5) return;
    canvas.drawPath(line.path.cut(tail, head), LineKit.stroke(LineKit.mix(12, 3.5, seg(p, 0.2, 0.85)), color.withValues(alpha: 1 - seg(p, 0.9, 1))));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final top = Rect.fromLTWH(0, 0, size.width, header);
    if (AppColors.dark || header <= 0) return _draw(canvas, AppColors.accent);
    // Cream over the green header, forest below it.
    canvas
      ..save()
      ..clipRect(top);
    _draw(canvas, AppColors.cream);
    canvas
      ..restore()
      ..save()
      ..clipRect(Rect.fromLTRB(0, header, size.width, size.height));
    _draw(canvas, AppColors.accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.p != p || old.header != header;
}

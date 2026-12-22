import 'dart:async';

import 'package:flutter/material.dart';

/// Motion tokens (DESIGN.md §9, D-105).
abstract final class Motion {
  static const fast = Duration(milliseconds: 140);
  static const base = Duration(milliseconds: 260);
  static const enter = Duration(milliseconds: 460);

  /// Quick start, long soft landing.
  static const out = Cubic(0.16, 1, 0.3, 1);

  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Shrinks its child a little while a finger is on it, so cards and big buttons feel pressed. It only listens: taps
/// still go to the InkWell inside. Moving the finger (a scroll) lets go.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true, this.scale = 0.975});
  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  Offset _at = Offset.zero;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final reduced = Motion.reduced(context);
    return Listener(
      onPointerDown: (e) {
        _at = e.position;
        if (!reduced) _set(true);
      },
      onPointerMove: (e) {
        if (_down && (e.position - _at).distance > 10) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? Motion.fast : Motion.base,
        curve: Motion.out,
        child: widget.child,
      ),
    );
  }
}

/// A block of a page that rises and fades into place when the page opens. Give the blocks of one page the [index]
/// 0, 1, 2… and they come in one after another. Plays once per
/// opened page (going back never makes the page blink); instant with the phone's "Remove animations" on.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.index = 0, this.rise = 22});
  final Widget child;
  final int index;

  /// How far below its place the block starts.
  final double rise;

  /// Later blocks all start together: a long list never keeps the reader waiting.
  static const step = Duration(milliseconds: 55);
  static const _maxSteps = 7;

  /// Wraps each of [children] in an [Entrance], counting up from [from].
  static List<Widget> list(List<Widget> children, {int from = 0}) =>
      [for (var i = 0; i < children.length; i++) Entrance(index: from + i, child: children[i])];

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final Duration _wait = Entrance.step * widget.index.clamp(0, Entrance._maxSteps);
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.enter + _wait);
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(_wait.inMilliseconds / (Motion.enter + _wait).inMilliseconds, 1, curve: Motion.out),
  );
  bool _started = false;

  /// Rows that come into view while the list is being scrolled are simply there; only the first screenful moves.
  bool _scrolled() {
    final p = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    return p != null && p.hasPixels && p.pixels > 4;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context) || (!_started && _scrolled())) {
      _c.value = 1;
    } else if (!_started) {
      unawaited(_c.forward().orCancel.catchError((_) {}));
    }
    _started = true;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _t,
        alwaysIncludeSemantics: true,
        child: AnimatedBuilder(
          animation: _t,
          builder: (_, child) => Transform.translate(offset: Offset(0, (1 - _t.value) * widget.rise), child: child),
          child: widget.child,
        ),
      );
}

/// Swaps the content of a page between tabs or steps: the new one slides in from the side it lies on while the old one
/// leaves the other way. [index] is the place of [child] in the row of tabs or steps.
class SlideSwitcher extends StatefulWidget {
  const SlideSwitcher({super.key, required this.index, required this.child, this.expand = true});
  final int index;
  final Widget child;

  /// True when the content fills the space it gets (a list); false when it has its own height.
  final bool expand;

  @override
  State<SlideSwitcher> createState() => _SlideSwitcherState();
}

class _SlideSwitcherState extends State<SlideSwitcher> {
  int _dir = 1;

  @override
  void didUpdateWidget(SlideSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.index != old.index) _dir = widget.index > old.index ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 340),
        layoutBuilder: (current, previous) => Stack(
          fit: widget.expand ? StackFit.expand : StackFit.loose,
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, a) {
          final incoming = child.key == ValueKey(widget.index);
          return AnimatedBuilder(
            animation: a,
            child: child,
            builder: (context, child) {
              final t = Motion.out.transform(a.value);
              return IgnorePointer(
                ignoring: !incoming,
                child: Opacity(
                  opacity: incoming ? t : (a.value * 2 - 1).clamp(0.0, 1.0),
                  child: FractionalTranslation(translation: Offset((1 - t) * (incoming ? _dir : -_dir) * 0.22, 0), child: child),
                ),
              );
            },
          );
        },
        child: KeyedSubtree(key: ValueKey(widget.index), child: widget.child),
      );
}

/// The bodies of the bottom tabs. All opened tabs stay alive; when the tab changes the new one slides in a little from
/// its side and fades over the old one. Tabs out of sight do not animate (their tickers are off).
class TabStage extends StatefulWidget {
  const TabStage({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<TabStage> createState() => _TabStageState();
}

class _TabStageState extends State<TabStage> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _from = null);
    });
  late final _t = CurvedAnimation(parent: _c, curve: Motion.out);
  int? _from;

  @override
  void didUpdateWidget(TabStage old) {
    super.didUpdateWidget(old);
    if (widget.index == old.index) return;
    if (Motion.reduced(context)) {
      _from = null;
      _c.value = 1;
      return;
    }
    _from = old.index;
    unawaited(_c.forward(from: 0).orCancel.catchError((_) {}));
  }

  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final from = _from;
    final dir = from == null || widget.index > from ? 1 : -1;
    // Keyed by place, so reordering keeps every tab's state; the new tab is drawn on top.
    Widget tab(int i) {
      final current = i == widget.index, leaving = i == from;
      return Offstage(
        key: ValueKey(i),
        offstage: !current && !leaving,
        child: TickerMode(
          enabled: current || leaving,
          child: IgnorePointer(
            ignoring: !current,
            child: AnimatedBuilder(
              animation: _t,
              child: RepaintBoundary(child: widget.children[i]),
              builder: (context, child) {
                final t = current && from != null ? _t.value : 1.0;
                final out = leaving ? _t.value : 0.0;
                // The old tab is gone early, so the two never read as one muddled page.
                return Opacity(
                  opacity: leaving ? (1 - out * 2.5).clamp(0.0, 1.0) : t.clamp(0.0, 1.0),
                  child: FractionalTranslation(translation: Offset((1 - t) * dir * 0.16 - out * dir * 0.05, 0), child: child),
                );
              },
            ),
          ),
        ),
      );
    }

    final order = [for (var i = 0; i < widget.children.length; i++) if (i != widget.index) i, widget.index];
    return Stack(fit: StackFit.expand, children: [for (final i in order) tab(i)]);
  }
}

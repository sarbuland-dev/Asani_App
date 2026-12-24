import 'dart:math' as math;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

/// The search field of the green header (board P2 S-06, D-109): no box, only a magnifier, the text and a line under it.
/// The line jumps under every new or deleted letter, and waves run along it while the app searches.
class LineSearchField extends StatefulWidget {
  const LineSearchField({super.key, required this.controller, required this.hint, required this.busy, required this.onChanged, required this.onClear, this.autofocus = false});
  final TextEditingController controller;
  final String hint;
  final bool busy;
  final bool autofocus;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  State<LineSearchField> createState() => _LineSearchFieldState();
}

class _LineSearchFieldState extends State<LineSearchField> with TickerProviderStateMixin {
  late final _jump = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  late final _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  final _scroll = ScrollController();
  late String _text = widget.controller.text;
  double _x = 0;

  static final _style = AppText.titleMedium.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.cream);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    // Each wave runs to its end, so a fast answer never cuts one in the middle.
    _wave.addStatusListener((s) {
      if (s == AnimationStatus.completed && widget.busy && mounted) _wave.forward(from: 0);
    });
  }

  void _changed() {
    final now = widget.controller.text;
    if (now == _text) return;
    _text = now;
    if (Motion.reduced(context)) return;
    final at = widget.controller.selection.isValid ? widget.controller.selection.extentOffset : now.length;
    final p = TextPainter(
        text: TextSpan(text: now.substring(0, math.min(at, now.length)), style: _style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context))
      ..layout();
    _x = p.width - (_scroll.hasClients ? _scroll.offset : 0);
    p.dispose();
    _jump.forward(from: 0);
  }

  @override
  void didUpdateWidget(LineSearchField old) {
    super.didUpdateWidget(old);
    if (widget.busy && !_wave.isAnimating && !Motion.reduced(context)) _wave.forward(from: 0);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _jump.dispose();
    _wave.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.dark ? AppColors.accent : AppColors.cream;
    return CustomPaint(
      painter: _FieldPainter(this, ink),
      child: Padding(
        padding: const EdgeInsets.only(left: 31),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: widget.controller,
              scrollController: _scroll,
              autofocus: widget.autofocus,
              textInputAction: TextInputAction.search,
              style: _style.copyWith(color: ink),
              cursorColor: ink,
              onChanged: widget.onChanged,
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: AppText.bodyLarge.copyWith(fontSize: 15, color: ink.withValues(alpha: 0.75)),
                filled: false,
                isCollapsed: true,
                contentPadding: const EdgeInsets.only(top: 14, bottom: 14),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          if (_text.isNotEmpty || widget.controller.text.isNotEmpty)
            IconButton(tooltip: 'Clear', color: ink, iconSize: 20, icon: const Icon(Icons.close_rounded), onPressed: widget.onClear),
        ]),
      ),
    );
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.s, this.ink) : super(repaint: Listenable.merge([s._jump, s._wave]));
  final _LineSearchFieldState s;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(0, size.height / 2 - 24);
    canvas.drawPath(LineKit.svg('M15.200 27.200A7 7 0 1 1 15.300 27.100L20 32'), LineKit.stroke(2.6, ink));
    canvas.restore();

    final y = size.height - 4, end = size.width - 2;
    const start = 32.0;
    final path = Path()..moveTo(start, y);
    final t = s._jump.value * 0.6, jumping = s._jump.isAnimating, waving = s._wave.isAnimating;
    if (jumping || waving) {
      final lx = (31 + s._x - 4).clamp(start, end);
      final c = 20 + s._wave.value * (end + 20);
      double g(double v) => math.exp(-v * v);
      for (var u = start + 3; u < end; u += 3) {
        var d = 0.0;
        if (jumping) d -= 10 * g((u - lx) / 11) * math.exp(-t * 6) * math.cos(t * 17);
        if (waving) d -= 11 * g((u - c) / 8) - 6 * g((u - c - 13) / 6);
        path.lineTo(u, y + d);
      }
    }
    path.lineTo(end, y);
    canvas.drawPath(path, LineKit.stroke(4, ink));
  }

  @override
  bool shouldRepaint(_FieldPainter old) => old.ink != ink;
}

/// The search results: dimmed while a new search runs, then the new ones rise in one after the other.
class SearchResultIn extends StatefulWidget {
  const SearchResultIn({super.key, required this.index, required this.run, required this.dim, required this.child});
  final int index;

  /// Changes with every search, which plays the entry again.
  final String run;
  final bool dim;
  final Widget child;

  @override
  State<SearchResultIn> createState() => _SearchResultInState();
}

class _SearchResultInState extends State<SearchResultIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  int get _delay => math.min(widget.index, 5) * 120;

  void _play() {
    if (Motion.reduced(context)) {
      _c.value = 1;
      return;
    }
    _c.duration = Duration(milliseconds: 450 + _delay);
    _c.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value == 0 && !_c.isAnimating) _play();
  }

  @override
  void didUpdateWidget(SearchResultIn old) {
    super.didUpdateWidget(old);
    if (old.run != widget.run) _play();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: widget.dim ? 0.32 : 1,
        duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 200),
        child: AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) {
            final p = LineKit.out(LineKit.seg(_c.value * (450 + _delay), _delay.toDouble(), 450.0 + _delay));
            return Opacity(opacity: 0.32 + 0.68 * p, child: Transform.translate(offset: Offset(0, 14 * (1 - p)), child: child));
          },
        ),
      );
}

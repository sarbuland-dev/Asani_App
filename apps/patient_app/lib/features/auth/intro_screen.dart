import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:asani_ui/asani_ui.dart';
import '../../data/providers.dart';

/// S-00 intro pages (board P1, D-109): shown once, on the first launch, before the login. One token's story in big
/// numbers: the numbers roll and stop on Token-11, the ring counts 3-2-1 people ahead, and a bell says "Now!". The page
/// colour blends while you swipe.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

const _pages = [
  ('Book your token.', "Choose a clinic, a doctor and who it's for. Done in under a minute."),
  ('Wait at home.', 'See who the clinic is serving now and how many are ahead of you, live.'),
  ('Go when called.', "We alert you at 3, 2 and 1 ahead, and when it's your turn."),
];

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.update(repo.settings.copyWith(introSeen: true));
    if (mounted) context.go('/login/email');
  }

  void _next() {
    if (_isLast) {
      _finish();
    } else if (Motion.reduced(context)) {
      _controller.jumpToPage(_index + 1);
    } else {
      _controller.nextPage(duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.intro;
    final reduced = Motion.reduced(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final at = (_controller.hasClients && _controller.position.haveDimensions ? _controller.page ?? 0 : _index.toDouble())
            .clamp(0.0, _pages.length - 1.0);
        final a = at.floor(), b = math.min(a + 1, _pages.length - 1), t = at - a;
        final page = Color.lerp(colors[a].page, colors[b].page, t)!;
        final ink = Color.lerp(colors[a].ink, colors[b].ink, t)!;
        final light = page.computeLuminance() > 0.5;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: light ? kStatusBarDark : kStatusBarLight,
          child: Scaffold(
            backgroundColor: page,
            body: SafeArea(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, 4, 14, 0),
                  child: SizedBox(
                    height: 52,
                    child: Row(children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                        child: const AsaniMark(size: 26, color: AppColors.cream),
                      ),
                      const SizedBox(width: 9),
                      Text('asani', style: AppText.titleLarge.copyWith(fontSize: 21, fontWeight: FontWeight.w800, color: ink)),
                      const Spacer(),
                      if (!_isLast)
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: ink),
                          onPressed: _finish,
                          child: const Text('Skip'),
                        ),
                    ]),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (_, i) => _Page(index: i),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, Gap.md, 26, Gap.xl),
                  child: Row(children: [
                    Semantics(
                      label: 'Page ${_index + 1} of ${_pages.length}',
                      child: Row(children: [
                        for (var i = 0; i < _pages.length; i++)
                          Builder(builder: (context) {
                            // The dot stretches as its page comes in.
                            final on = (1 - (at - i).abs()).clamp(0.0, 1.0);
                            return Container(
                              margin: const EdgeInsets.only(right: 7),
                              width: 9 + 21 * on,
                              height: 9,
                              decoration:
                                  BoxDecoration(color: ink.withValues(alpha: 0.35 + 0.65 * on), borderRadius: BorderRadius.circular(5)),
                            );
                          }),
                      ]),
                    ),
                    const SizedBox(width: Gap.md),
                    // Shrinks on tiny phones with large text instead of overflowing.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                            fit: BoxFit.scaleDown, child: _NextButton(last: _isLast, onTap: _next, color: ink, onColor: page, still: reduced)),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Round arrow button; on the last page it widens to "Get started". The arrow nudges to the right.
class _NextButton extends StatelessWidget {
  const _NextButton({required this.last, required this.onTap, required this.color, required this.onColor, required this.still});
  final bool last, still;
  final VoidCallback onTap;
  final Color color, onColor;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: last ? 'Get started' : 'Next',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: color,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedSize(
              duration: still ? Duration.zero : const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              child: Container(
                height: 60,
                constraints: const BoxConstraints(minWidth: 60),
                padding: EdgeInsets.symmetric(horizontal: last ? 22 : 17),
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (last) ...[
                    Text('Get started', style: AppText.labelLarge.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: onColor)),
                    const SizedBox(width: 10),
                  ],
                  LineStory(
                    seconds: 0,
                    loop: true,
                    child: Icon(Icons.arrow_forward_rounded, color: onColor, size: 26),
                    builder: (_, t, child) => Transform.translate(offset: Offset(2 - 2 * math.cos(t / 2.4 * 2 * math.pi), 0), child: child),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Page extends StatelessWidget {
  const _Page({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.intro[index];
    final (title, body) = _pages[index];
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ExcludeSemantics(
            child: LineStory(
              seconds: 2.4,
              loop: index > 0,
              builder: (context, t, _) => CustomPaint(
                // What the words leave free; large text gets the room it needs.
                size: Size(box.maxWidth, math.max(150, box.maxHeight - MediaQuery.textScalerOf(context).scale(134))),
                painter: _ArtPainter(index, t, c, AppColors.dark),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, Gap.md, 26, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title, style: AppText.headline.copyWith(fontSize: 36, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -1, color: c.ink)),
              ),
              const SizedBox(height: Gap.sm),
              Text(body, style: AppText.bodyLarge.copyWith(fontSize: 17, height: 1.45, fontWeight: FontWeight.w500, color: c.soft)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The three pictures, drawn 390 x 500.
class _ArtPainter extends CustomPainter {
  _ArtPainter(this.index, this.t, this.c, this.dark);
  final int index;
  final double t;
  final ({Color page, Color ink, Color soft, Color line, Color plate}) c;
  final bool dark;

  static const _roll = Cubic(0.2, 0.85, 0.25, 1);

  void _rings(Canvas canvas, Offset at, Color color) {
    for (var i = 0; i < 3; i++) {
      final p = (t / 3 + i / 3) % 1;
      canvas.drawCircle(at, 150 * (0.6 + 0.9 * p), LineKit.stroke(3, color.withValues(alpha: 0.7 * (1 - p))));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / 390, size.height / (index == 1 ? 400 : 500));
    canvas.translate((size.width - 390 * s) / 2, size.height / 2 - 250 * s);
    canvas.scale(s);
    switch (index) {
      case 0:
        _numbers(canvas, size, s);
      case 1:
        _count(canvas);
      default:
        _now(canvas);
    }
  }

  void _numbers(Canvas canvas, Size size, double s) {
    final y = 384 * (1 - _roll.transform(LineKit.seg(t, 0, 2)));
    final bounds = Rect.fromLTWH(-200, 250 - size.height / s / 2, 790, size.height / s);
    canvas.saveLayer(bounds, Paint());
    for (var i = 7; i <= 14; i++) {
      final mine = i == 11;
      final at = 235.0 + (i - 11) * 96 + (i > 11 ? 44 : 0) + y;
      if (at < bounds.top - 60 || at > bounds.bottom + 60) continue;
      final style = AppText.displaySmall.copyWith(fontSize: 78, height: 1, fontWeight: FontWeight.w800, letterSpacing: -3.5);
      LineKit.text(
          canvas,
          'Token-${i.toString().padLeft(2, '0')}',
          Offset(195, at),
          mine
              ? style.copyWith(color: c.ink)
              : style.copyWith(
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.8
                    ..color = c.line));
    }
    // The numbers fade out at the top and the bottom.
    canvas.drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
            stops: [0, 0.22, 0.78, 1],
          ).createShader(bounds));
    canvas.restore();
    final z = LineKit.pop(LineKit.seg(t, 1.8, 2.2));
    if (z <= 0) return;
    canvas.save();
    canvas.translate(195, 303);
    canvas.scale(z);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 160, height: 38), const Radius.circular(19)), Paint()..color = c.plate);
    LineKit.text(canvas, 'This one is yours', Offset.zero, AppText.labelLarge.copyWith(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.page));
    canvas.restore();
  }

  void _count(Canvas canvas) {
    const at = Offset(195, 250);
    final arc = dark ? c.soft : AppColors.primaryLight;
    _rings(canvas, at, arc);
    canvas.drawCircle(at, 172, Paint()..color = c.plate);
    canvas.drawCircle(at, 156, LineKit.stroke(15, c.line));
    final loop = t % 6;
    const parts = [0.3, 0.62, 0.92, 0.3];
    final i = loop ~/ 2, u = loop % 2;
    final p = LineKit.io(LineKit.seg(u, 1.7, 2));
    canvas.drawArc(Rect.fromCircle(center: at, radius: 156), -math.pi / 2, LineKit.mix(parts[i], parts[i + 1], p) * 2 * math.pi, false, LineKit.stroke(15, arc));
    void digit(int n, double show, double dy) {
      if (show <= 0) return;
      LineKit.text(canvas, '$n', at + Offset(0, -15 + dy),
          AppText.displaySmall.copyWith(fontSize: 230, height: 1, letterSpacing: 0, fontWeight: FontWeight.w800, color: c.ink.withValues(alpha: show)));
    }

    // One number rises out while the next one rises in.
    digit(3 - i, 1 - p, -14 * p);
    if (p > 0) digit(3 - (i + 1) % 3, p, 14 * (1 - p));
    LineKit.text(canvas, 'ahead of you', at + const Offset(0, 110), AppText.titleMedium.copyWith(fontSize: 20, fontWeight: FontWeight.w600, color: c.soft));
  }

  void _now(Canvas canvas) {
    const at = Offset(195, 138);
    _rings(canvas, at, c.ink);
    canvas.drawCircle(at, 82, Paint()..color = c.plate);
    final u = (t % 1.6) / 1.6;
    final swing = u < 0.5 ? math.sin(u / 0.5 * 4 * math.pi) * 14 : 0.0;
    canvas.save();
    canvas.translate(195, 128);
    canvas.rotate(swing * math.pi / 180);
    canvas.translate(-43.2, -33.2);
    canvas.scale(3.6);
    canvas.drawPath(LineKit.svg('M18 8a6 6 0 0 0 -12 0c0 7 -3 9 -3 9h18s-3 -2 -3 -9M13.7 21a2 2 0 0 1 -3.4 0'), LineKit.stroke(2.2, c.page));
    canvas.restore();
    canvas.save();
    canvas.translate(195, 341);
    canvas.scale(1 + 0.07 * math.sin(math.min(1, u / 0.6) * math.pi));
    LineKit.text(canvas, 'Now!', Offset.zero, AppText.displaySmall.copyWith(fontSize: 122, height: 1, letterSpacing: -6, fontWeight: FontWeight.w800, color: c.ink));
    canvas.restore();
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(50, 421, 290, 48), const Radius.circular(24)), Paint()..color = c.line);
    LineKit.text(canvas, 'Token-11 · go to Dr. Ayesha', const Offset(195, 445), AppText.titleMedium.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: c.ink));
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.t != t || old.dark != dark;
}

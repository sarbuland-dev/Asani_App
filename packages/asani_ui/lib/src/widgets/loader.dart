import 'dart:math' as math;

import 'dart:ui' show ImageFilter, PathMetric;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Loading indicator made from the logo "a" (PRD D-36, option A "Draw"):
/// the bowl and then the stem write themselves like a pen, then wipe away,
/// on a 2.4 s loop. One smooth ease in and out per half (no hard hold),
/// with a short fade at the loop seam so the round caps never pop. Used instead of the plain circular spinner.
///
/// Logo colours only (green on cream, or cream on green). Without a [color] it is green on light pages and cream on dark.
/// With "reduce motion" on, the mark is shown still.
class AsaniLoader extends StatefulWidget {
  const AsaniLoader({super.key, this.size = 48, this.color, this.semanticLabel = 'Loading'});
  final double size;
  final Color? color;
  final String semanticLabel;

  @override
  State<AsaniLoader> createState() => _AsaniLoaderState();
}

class _AsaniLoaderState extends State<AsaniLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? (AppColors.dark ? AppColors.cream : AppColors.primary);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
    return Semantics(
      label: widget.semanticLabel,
      child: SizedBox.square(
        dimension: widget.size,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(painter: _DrawPainter(color, still ? null : _c.value)),
          ),
        ),
      ),
    );
  }
}

class _DrawPainter extends CustomPainter {
  _DrawPainter(this.color, this.t);
  final Color color;

  /// Loop position 0..1, or null to draw the whole mark (reduce motion).
  final double? t;

  static const _ease = Curves.easeInOutSine;
  static const _deg = math.pi / 180;

  static final Path _bowl = Path()..addArc(Rect.fromCircle(center: const Offset(40, 56), radius: 22), -80 * _deg, -262 * _deg);
  static final Path _stem = Path()
    ..moveTo(62, 34)
    ..lineTo(62, 64)
    ..quadraticBezierTo(62, 80, 75, 74)
    ..lineTo(86, 62);

  /// Path lengths are measured once, not on every frame.
  static final _cache = <Path, List<PathMetric>>{};
  static List<PathMetric> _metrics(Path p) => _cache.putIfAbsent(p, () => p.computeMetrics().toList());

  /// Visible part (start, end) of a stroke, each 0..1, at loop time [x]:
  /// draws in over the first half, wipes out over the second.
  static (double, double) _window(double x) {
    if (x < 0.5) return (0, _ease.transform(x / 0.5));
    return (_ease.transform((x - 0.5) / 0.5), 1);
  }

  /// Fade in/out over the first and last 6 % of the loop.
  static double _alpha(double x) => x < 0.06 ? x / 0.06 : (x > 0.94 ? (1 - x) / 0.06 : 1);

  void _stroke(Canvas canvas, Path path, Paint paint, double delay) {
    if (t == null) {
      canvas.drawPath(path, paint);
      return;
    }
    final x = (t! - delay) % 1.0;
    final (a, b) = _window(x);
    if (b - a <= 0.001) return;
    final p = Paint()
      ..color = paint.color.withValues(alpha: paint.color.a * _alpha(x))
      ..style = paint.style
      ..strokeWidth = paint.strokeWidth
      ..strokeCap = paint.strokeCap
      ..strokeJoin = paint.strokeJoin
      ..isAntiAlias = true;
    for (final m in _metrics(path)) {
      canvas.drawPath(m.extractPath(a * m.length, b * m.length), p);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);
    canvas.translate(2, -4);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    _stroke(canvas, _bowl, paint, 0);
    // The stem follows the bowl by 0.15 s, like the pen moving on.
    _stroke(canvas, _stem, paint, 0.15 / 2.4);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DrawPainter old) => old.t != t || old.color != color;
}

/// The logo loader in the middle of the space a list or card will fill (D-108: no skeletons). [height] keeps that space
/// inside a scrolling page; without it the loader is centred in whatever room there is.
class LoadingArea extends StatelessWidget {
  const LoadingArea({super.key, this.height});
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(height: height, child: const Center(child: AsaniLoader(size: 56)));
}

/// Pull to refresh with the logo loader instead of the plain circle (D-108).
class AsaniRefresh extends StatefulWidget {
  const AsaniRefresh({super.key, required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<AsaniRefresh> createState() => _AsaniRefreshState();
}

class _AsaniRefreshState extends State<AsaniRefresh> {
  bool _shown = false;

  void _status(RefreshIndicatorStatus? s) {
    final shown = switch (s) {
      RefreshIndicatorStatus.drag ||
      RefreshIndicatorStatus.armed ||
      RefreshIndicatorStatus.snap ||
      RefreshIndicatorStatus.refresh =>
        true,
      _ => false,
    };
    if (shown != _shown && mounted) setState(() => _shown = shown);
  }

  // Long enough to see the logo draw itself, even when the data comes at once.
  Future<void> _refresh() => Future.wait([widget.onRefresh(), Future<void>.delayed(const Duration(milliseconds: 1200))]);

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.passthrough, children: [
        RefreshIndicator.noSpinner(onRefresh: _refresh, onStatusChange: _status, child: widget.child),
        Positioned(
          top: MediaQuery.paddingOf(context).top + Gap.sm,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: AnimatedSwitcher(
                duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? Duration.zero : const Duration(milliseconds: 220),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(position: Tween(begin: const Offset(0, -0.6), end: Offset.zero).animate(a), child: child),
                ),
                child: _shown
                    ? Container(
                        width: 52,
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: AppColors.raised, shape: BoxShape.circle, boxShadow: AppColors.cardShadow),
                        child: const AsaniLoader(size: 30, semanticLabel: 'Refreshing'),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ]);
}

/// Full-screen wait (DESIGN §6, D-36): a blurred outline of a screen with the
/// logo loader in the middle and a short message at the bottom. The real data is not there yet, so
/// the blurred layer is a placeholder (header + a few blocks), not content.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key, this.message = 'Loading…'});
  final String message;

  @override
  Widget build(BuildContext context) {
    Widget block(double h, {double opacity = 1}) => Opacity(
          opacity: opacity,
          child: Container(height: h, decoration: BoxDecoration(color: AppColors.muted, borderRadius: BorderRadius.circular(Radii.card))),
        );
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(fit: StackFit.expand, children: [
        ExcludeSemantics(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
            // Decorative only: on short screens the blocks just run off the bottom.
            child: ClipRect(
              child: OverflowBox(
              alignment: Alignment.topCenter,
              maxHeight: double.infinity,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                height: 220,
                decoration: AppColors.headerBox(),
              ),
              Padding(
                padding: const EdgeInsets.all(Gap.screen),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  block(56),
                  const SizedBox(height: Gap.md),
                  block(90),
                  const SizedBox(height: Gap.md),
                  block(130),
                  const SizedBox(height: Gap.md),
                  block(70, opacity: 0.7),
                ]),
              ),
            ]),
            ),
            ),
          ),
        ),
        ColoredBox(color: AppColors.background.withValues(alpha: 0.55)),
        // Loader alone in the middle; the message sits at the bottom.
        const Center(child: AsaniLoader(size: 64)),
        Positioned(
          left: Gap.screen,
          right: Gap.screen,
          bottom: 48,
          child: SafeArea(top: false, child: Text(message, textAlign: TextAlign.center, style: AppText.labelLarge)),
        ),
      ]),
    );
  }
}

import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark, or follow the phone (D-103, board P18). Until the user pulls the lamp cord for the first time the app
/// follows the phone and the Account row says "System".
enum Appearance {
  system,
  light,
  dark;

  String get label => switch (this) { system => 'System', light => 'Light', dark => 'Dark' };
}

const _prefsKey = 'appearance';

class AppearanceNotifier extends Notifier<Appearance> {
  @override
  Appearance build() {
    _load();
    return Appearance.system;
  }

  Future<void> _load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_prefsKey);
    final found = Appearance.values.where((a) => a.name == saved).firstOrNull;
    if (found != null && found != state) state = found;
  }

  Future<void> set(Appearance value) async {
    state = value;
    await (await SharedPreferences.getInstance()).setString(_prefsKey, value.name);
  }
}

final appearanceProvider = NotifierProvider<AppearanceNotifier, Appearance>(AppearanceNotifier.new);

/// The phone's own light / dark setting, kept up to date.
class _PlatformBrightness extends Notifier<Brightness> with WidgetsBindingObserver {
  @override
  Brightness build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    return WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  void didChangePlatformBrightness() => state = WidgetsBinding.instance.platformDispatcher.platformBrightness;
}

final platformBrightnessProvider = NotifierProvider<_PlatformBrightness, Brightness>(_PlatformBrightness.new);

/// Is the app dark right now?
bool resolveDark(Appearance a, Brightness platform) => switch (a) {
      Appearance.dark => true,
      Appearance.light => false,
      Appearance.system => platform == Brightness.dark,
    };

/// Marks every widget dirty so the colours (read when each widget builds) are read again.
void rebuildEverything() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

final appearanceHostKey = GlobalKey<AppearanceHostState>();

/// Wraps the app. [switchTheme] takes a picture of the screen, changes the theme under it and lets the new theme
/// spread out from a point with a soft edge, like the light of the lamp (board P18).
class AppearanceHost extends StatefulWidget {
  const AppearanceHost({super.key, required this.child});
  final Widget child;

  @override
  State<AppearanceHost> createState() => AppearanceHostState();
}

class AppearanceHostState extends State<AppearanceHost> with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final AnimationController _c;
  ui.Image? _old;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  }
  Offset _origin = Offset.zero;

  @override
  void dispose() {
    _c.dispose();
    _old?.dispose();
    super.dispose();
  }

  /// Runs [apply] (which must flip the theme) and reveals the result from [origin] (global position).
  Future<void> switchTheme(Offset origin, VoidCallback apply) async {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      apply();
      return;
    }
    ui.Image? shot;
    try {
      final boundary = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      shot = await boundary?.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (_) {
      shot = null;
    }
    if (!mounted) return;
    if (shot == null) {
      apply();
      return;
    }
    setState(() {
      _old?.dispose();
      _old = shot;
      _origin = origin;
    });
    apply();
    await _c.forward(from: 0);
    if (!mounted) return;
    setState(() {
      _old?.dispose();
      _old = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    return Stack(textDirection: TextDirection.ltr, children: [
      Positioned.fill(child: RepaintBoundary(key: _boundary, child: widget.child)),
      if (old != null)
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(painter: _RevealPainter(old, _origin, Curves.easeInOut.transform(_c.value) * 900)),
            ),
          ),
        ),
    ]);
  }
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.image, this.origin, this.radius);
  final ui.Image image;
  final Offset origin;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.saveLayer(rect, Paint());
    canvas.drawImageRect(image, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()), rect, Paint());
    if (radius > 0) {
      final soft = (radius - 110).clamp(0.0, radius) / radius;
      canvas.drawCircle(
        origin,
        radius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = ui.Gradient.radial(origin, radius, const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], [0, soft, 1]),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RevealPainter old) => old.radius != radius || old.image != image;
}

/// Switches the whole app to [target] with the reveal from [origin].
Future<void> changeAppearance(WidgetRef ref, Appearance target, Offset origin) async {
  final platform = ref.read(platformBrightnessProvider);
  await appearanceHostKey.currentState?.switchTheme(origin, () {
    AppColors.dark = resolveDark(target, platform);
    ref.read(appearanceProvider.notifier).set(target);
    WidgetsBinding.instance.addPostFrameCallback((_) => rebuildEverything());
  });
  if (appearanceHostKey.currentState == null) {
    AppColors.dark = resolveDark(target, platform);
    await ref.read(appearanceProvider.notifier).set(target);
  }
}

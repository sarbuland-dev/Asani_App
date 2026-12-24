import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'line_paint.dart';

/// Light or dark (D-103, D-107). The app is light until the user drags the logo slider in Account (board P18); it
/// does not follow the phone's own setting.
enum Appearance {
  light,
  dark;

  String get label => switch (this) { light => 'Light', dark => 'Dark' };
}

const _prefsKey = 'appearance';

class AppearanceNotifier extends Notifier<Appearance> {
  @override
  Appearance build() {
    _load();
    return Appearance.light;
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

/// Is the app drawn dark right now?
final appDarkProvider = Provider<bool>((ref) => ref.watch(appearanceProvider) == Appearance.dark);

/// Marks every widget dirty so the colours (read when each widget builds) are read again.
void rebuildEverything() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

final appearanceHostKey = GlobalKey<AppearanceHostState>();

/// Wraps the app and lets the line paint the new theme over it (board P18, D-109): the theme changes at once underneath,
/// while a picture of the old page on top is wiped away along the line's way. Taps wait until it is done.
class AppearanceHost extends ConsumerStatefulWidget {
  const AppearanceHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AppearanceHost> createState() => AppearanceHostState();
}

class AppearanceHostState extends ConsumerState<AppearanceHost> with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final AnimationController _c;
  ({ui.Image image, Rect slider, bool toDark, Color line})? _old;

  bool get painting => _old != null;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: LinePaintPainter.duration);
  }

  @override
  void dispose() {
    _c.dispose();
    _old?.image.dispose();
    super.dispose();
  }

  /// Changes the theme. [slider] is the logo slider's place on the screen, where the line starts; without it, or with
  /// "Remove animations" on, the theme changes with no movement.
  void change(Appearance target, {Rect? slider}) {
    if (painting) return;
    if (slider != null && !Motion.reduced(context)) {
      try {
        final box = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        // Twice the size is sharp enough for the moment it is on screen, and light on small phones.
        final image = box.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0));
        setState(() => _old = (image: image, slider: slider, toDark: target == Appearance.dark, line: AppColors.accent));
        _c.forward(from: 0).orCancel.then((_) => _clear()).catchError((_) {});
      } catch (_) {
        // No picture: the theme just changes.
      }
    }
    ref.read(appearanceProvider.notifier).set(target);
  }

  void _clear() {
    final old = _old;
    if (old == null || !mounted) return;
    setState(() => _old = null);
    // The picture may still be on the layer being replaced.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.image.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    return Stack(textDirection: TextDirection.ltr, fit: StackFit.expand, children: [
      RepaintBoundary(key: _boundary, child: widget.child),
      if (old != null)
        AbsorbPointer(
          child: CustomPaint(painter: LinePaintPainter(image: old.image, slider: old.slider, toDark: old.toDark, line: old.line, progress: _c)),
        ),
    ]);
  }
}

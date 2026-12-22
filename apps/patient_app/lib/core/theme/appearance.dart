import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'token_tear.dart';

/// Light or dark (D-103, D-106, D-107). The app is light until the user drags the logo slider in Account (board P18); it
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

/// The theme shown for a moment while the user drags the logo slider, before it is chosen. Null the rest of the time.
class _PreviewDark extends Notifier<bool?> {
  @override
  bool? build() => null;
  void show(bool? dark) => state = dark;
}

final _previewDarkProvider = NotifierProvider<_PreviewDark, bool?>(_PreviewDark.new);

/// Is the app drawn dark right now (the choice, or the preview while dragging)?
final appDarkProvider =
    Provider<bool>((ref) => ref.watch(_previewDarkProvider) ?? ref.watch(appearanceProvider) == Appearance.dark);

/// Marks every widget dirty so the colours (read when each widget builds) are read again.
void rebuildEverything() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

/// Switches the whole app at once, with no movement.
void changeAppearance(WidgetRef ref, Appearance target) => ref.read(appearanceProvider.notifier).set(target);

final appearanceHostKey = GlobalKey<AppearanceHostState>();

/// Wraps the app and plays the token tear (board P18, D-106). When the user takes hold of the logo slider the screen
/// becomes a paper token: a picture of the old theme lies on top and the real app, already in the new theme, is
/// underneath. The tear follows the finger. Let go early and it closes; let go past halfway and it rips, the halves
/// fly off and the new theme comes forward.
class AppearanceHost extends ConsumerStatefulWidget {
  const AppearanceHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AppearanceHost> createState() => AppearanceHostState();
}

class AppearanceHostState extends ConsumerState<AppearanceHost> with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  TokenTear? _tear;

  /// The paper is still on the screen (the stars at the end don't count: the app is free again).
  bool get tearing => _tear != null && !_tear!.paperGone;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _tear?.dispose();
    super.dispose();
  }

  /// Takes hold of the token. [slider] is the slider's place on the screen. False when it can't (no picture, or a tear
  /// is still running): the caller then switches without the movement.
  bool begin(Rect slider) {
    if (tearing) return false;
    final last = _tear;
    if (last != null) {
      // Only the stars of the tear before are left: end them.
      _ticker.stop();
      ref.read(_previewDarkProvider.notifier).show(null);
      WidgetsBinding.instance.addPostFrameCallback((_) => last.dispose());
    }
    ui.Image? shot;
    final Size size;
    try {
      final box = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      size = box.size;
      // Twice the size is sharp enough for the second it is on screen, and light on small phones.
      shot = box.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0));
    } catch (_) {
      return false;
    }
    final fromDark = ref.read(appDarkProvider);
    final tear = TokenTear(image: shot, size: size, slider: slider, fromDark: fromDark);
    setState(() => _tear = tear);
    ref.read(_previewDarkProvider.notifier).show(!fromDark);
    _last = Duration.zero;
    _ticker.start();
    return true;
  }

  /// How far the knob has been dragged to the other side, 0–1.
  void drag(double progress) => _tear?.drag(progress);

  /// The finger is up. True when the theme changes.
  bool release() {
    final tear = _tear;
    if (tear == null || !tear.release()) return false;
    ref.read(appearanceProvider.notifier).set(tear.fromDark ? Appearance.light : Appearance.dark);
    return true;
  }

  void _tick(Duration now) {
    final tear = _tear;
    if (tear == null) return;
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.04);
    _last = now;
    tear.step(dt);
    if (!tear.done) return;
    _ticker.stop();
    // Ripped: the choice is saved, the preview is no longer needed. Closed: this puts the old theme back.
    ref.read(_previewDarkProvider.notifier).show(null);
    void clear() {
      if (!mounted) return;
      setState(() => _tear = null);
      // The picture may still be on the layer being replaced.
      WidgetsBinding.instance.addPostFrameCallback((_) => tear.dispose());
    }

    if (tear.ripped) {
      clear();
    } else {
      // The picture stays until the old theme is drawn again under it: the flag, then every widget.
      WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => clear()));
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tear = _tear;
    final app = RepaintBoundary(key: _boundary, child: widget.child);
    return Stack(textDirection: TextDirection.ltr, fit: StackFit.expand, children: [
      // Always the same widgets, so the app under it keeps its state.
      ColoredBox(
        color: tear == null ? const Color(0x00000000) : const Color(0xFF00110F),
        child: AnimatedBuilder(
          animation: tear ?? kAlwaysDismissedAnimation,
          child: app,
          builder: (_, child) => Transform.scale(
            scale: tear?.newScale ?? 1,
            child: ClipRRect(
              clipBehavior: tear == null ? Clip.none : Clip.antiAlias,
              borderRadius: BorderRadius.circular(tear?.newCorner ?? 0),
              child: child,
            ),
          ),
        ),
      ),
      if (tear != null) IgnorePointer(child: CustomPaint(painter: TokenTearPainter(tear))),
    ]);
  }
}

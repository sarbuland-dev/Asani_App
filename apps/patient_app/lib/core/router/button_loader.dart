import 'dart:async';

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'line_page.dart';

/// Marks the part of a pressable card that looks like its button ("View", "Book"): the loader shows in it, and the line
/// starts there.
class LoaderSpot extends SingleChildRenderObjectWidget {
  const LoaderSpot({super.key, required this.color, required super.child});
  final Color color;

  @override
  RenderLoaderSpot createRenderObject(BuildContext context) => RenderLoaderSpot(color);

  @override
  void updateRenderObject(BuildContext context, RenderLoaderSpot renderObject) => renderObject.color = color;
}

class RenderLoaderSpot extends RenderProxyBox {
  RenderLoaderSpot(this.color);
  Color color;
}

/// Board P9: the pressed button waits for the next page's data with the logo loader inside it. A small button shows only
/// the logo; a card keeps its content and gets the logo at its right end.
class ButtonLoader extends StatelessWidget {
  const ButtonLoader({super.key, required this.button});
  final Pressed button;

  @override
  Widget build(BuildContext context) {
    final r = button.rect, card = r.height > 76;
    final own = button.color;
    final color = card ? AppColors.raised : (own == null || own.a < 0.5 ? AppColors.fill : own);
    final ink = color.computeLuminance() > 0.35 ? AppColors.primary : (AppColors.dark ? AppColors.accent : AppColors.cream);
    final logo = AsaniLoader(size: 22, color: ink);
    final content = r.width < 124
        ? logo
        : Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            logo,
            const SizedBox(width: 10),
            Flexible(child: Text('Loading…', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelLarge.copyWith(fontSize: 15, color: ink, fontWeight: FontWeight.w700))),
          ]);
    return Stack(children: [
      Positioned.fromRect(
        rect: r,
        child: Semantics(
          liveRegion: true,
          label: 'Loading',
          excludeSemantics: true,
          child: card
              ? Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Material(color: color, shape: const CircleBorder(), child: SizedBox.square(dimension: 40, child: Center(child: logo))),
                  ),
                )
              : PhysicalShape(
                  color: color,
                  clipper: button.clipper ?? const ShapeBorderClipper(shape: StadiumBorder()),
                  child: Material(type: MaterialType.transparency, child: Center(child: content)),
                ),
        ),
      ),
    ]);
  }
}

/// The next page could not load: the reason, above the button that was pressed. Goes away at the next press or by itself.
class ButtonProblem extends StatefulWidget {
  const ButtonProblem._(this.button, this.reason);
  final Rect button;
  final String reason;

  static OverlayEntry? _entry;

  static void show(OverlayState overlay, Rect button, String reason) {
    hide();
    overlay.insert(_entry = OverlayEntry(builder: (_) => ButtonProblem._(button, reason)));
  }

  static void hide() {
    final entry = _entry;
    _entry = null;
    if (entry == null) return;
    if (entry.mounted) entry.remove();
    entry.dispose();
  }

  @override
  State<ButtonProblem> createState() => _ButtonProblemState();
}

class _ButtonProblemState extends State<ButtonProblem> {
  late final Timer _timer = Timer(const Duration(seconds: 6), ButtonProblem.hide);

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), b = widget.button, above = b.top > size.height * 0.25;
    return Positioned(
      left: 20,
      right: 20,
      bottom: above ? size.height - b.top + 10 : null,
      top: above ? null : b.bottom + 10,
      child: IgnorePointer(
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: AppColors.dangerContainer,
            elevation: 3,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Icon(Icons.error_outline_rounded, size: 20, color: AppColors.dangerText),
                const SizedBox(width: 10),
                Expanded(child: Text(widget.reason, style: AppText.bodyMedium.copyWith(color: AppColors.dangerText))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

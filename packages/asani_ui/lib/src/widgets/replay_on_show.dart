import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// D-102: entry animations play again every time the user comes back to a screen or tab.
///
/// A tab that is kept alive in the shell, or a page below a pushed page, has its tickers switched off while it is out
/// of sight ([TickerMode]). When they switch on again the screen is shown again, so [onShown] runs and the widget can
/// restart its entry animation. It does not run for the first build (the widget plays its own first animation).
mixin ReplayOnShow<T extends StatefulWidget> on State<T> {
  ValueListenable<TickerModeData>? _visible;
  bool _wasVisible = true;

  /// Called after the widget becomes visible again. Restart the entry animation here.
  void onShown();

  /// Called when the widget goes out of sight. Put the entry animation back to its start here, so that nothing flashes
  /// in its finished state when the screen comes back.
  void onHidden() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = TickerMode.getValuesNotifier(context);
    if (!identical(next, _visible)) {
      _visible?.removeListener(_changed);
      _visible = next;
      _wasVisible = next.value.enabled;
      next.addListener(_changed);
    }
  }

  void _changed() {
    final now = _visible!.value.enabled;
    final back = now && !_wasVisible;
    final gone = !now && _wasVisible;
    _wasVisible = now;
    if (gone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_visible!.value.enabled) onHidden();
      });
      return;
    }
    if (!back) return;
    // The notifier fires while the tree is being built; replay after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) onShown();
    });
  }

  @override
  void dispose() {
    _visible?.removeListener(_changed);
    super.dispose();
  }
}

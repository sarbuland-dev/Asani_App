import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Prints an HTML document through the browser (C-07). A hidden iframe
/// holds the page so the app itself is not printed. With Chrome's
/// `--kiosk-printing` shortcut no dialog appears (Help page).
void printHtml(String html) {
  final frame = web.HTMLIFrameElement()
    ..style.position = 'fixed'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0';
  late StreamSubscription<web.Event> sub;
  sub = frame.onLoad.listen((_) {
    sub.cancel();
    frame.contentWindow?.focus();
    frame.contentWindow?.print();
    Timer(const Duration(seconds: 60), () => frame.remove());
  });
  frame.srcdoc = html.toJS;
  web.document.body!.append(frame);
}

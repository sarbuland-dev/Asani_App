/// Printing through the browser (with a stand-in for tests), and the HTML
/// helpers the printed pages use.
library;

import 'package:qr/qr.dart';

export 'print_stub.dart' if (dart.library.js_interop) 'print_web.dart';

/// Escapes text for HTML.
String esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// A QR code as an inline SVG string.
String qrSvg(String data, {int size = 120, String color = '#0F172A'}) {
  final img = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));
  final n = img.moduleCount;
  final b = StringBuffer();
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (img.isDark(y, x)) b.write('M$x ${y}h1v1h-1z');
    }
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$size" viewBox="-2 -2 ${n + 4} ${n + 4}" '
      'shape-rendering="crispEdges"><rect x="-2" y="-2" width="${n + 4}" height="${n + 4}" fill="#fff"/>'
      '<path d="$b" fill="$color"/></svg>';
}

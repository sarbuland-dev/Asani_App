/// CSV and the browser's download / clipboard. The browser parts have a
/// stand-in, so the whole app can run in tests.
library;

export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';

/// Builds one CSV line, quoting where needed.
String csvRow(List<Object?> cells) => cells.map((c) {
      final s = (c ?? '').toString();
      return s.contains(RegExp(r'[",\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
    }).join(',');

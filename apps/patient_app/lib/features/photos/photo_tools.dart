import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:image/image.dart' as img;

/// A picked photo made ready for the fit screen: turned upright (phones store a turn flag in the file),
/// no longer than 1600 px on its longest side, and re-saved as a JPEG. [width] and [height] are what
/// the screen will show.
class PreparedPhoto {
  const PreparedPhoto(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width;
  final int height;
}

/// Photos are stored small: a 512 px square JPEG is a few dozen KB (the bucket allows 1 MB, D-87).
const photoSide = 512;
const _maxPicked = 1600;

/// Throws [FormatException] when [source] is not a picture.
Future<PreparedPhoto> preparePicked(Uint8List source) => Isolate.run(() {
      final decoded = img.decodeImage(source);
      if (decoded == null) throw const FormatException('Not a picture');
      var photo = img.bakeOrientation(decoded);
      if (photo.width > _maxPicked || photo.height > _maxPicked) {
        photo = photo.width >= photo.height ? img.copyResize(photo, width: _maxPicked) : img.copyResize(photo, height: _maxPicked);
      }
      return PreparedPhoto(Uint8List.fromList(img.encodeJpg(photo, quality: 90)), photo.width, photo.height);
    });

/// The picture turned a quarter ([clockwise] or not). The result is a new prepared photo (width and height swap).
Future<PreparedPhoto> turnQuarter(PreparedPhoto photo, {required bool clockwise}) => Isolate.run(() {
      final decoded = img.decodeJpg(photo.bytes) ?? (throw const FormatException('Not a picture'));
      final turned = img.copyRotate(decoded, angle: clockwise ? 90 : 270);
      return PreparedPhoto(Uint8List.fromList(img.encodeJpg(turned, quality: 90)), turned.width, turned.height);
    });

/// The framed square ([area], in the picture's own pixels) as a 512 px JPEG.
Future<Uint8List> cropToJpeg(Uint8List prepared, Rect area) => Isolate.run(() {
      final photo = img.decodeJpg(prepared) ?? (throw const FormatException('Not a picture'));
      final x = area.left.round().clamp(0, photo.width - 1);
      final y = area.top.round().clamp(0, photo.height - 1);
      final side = area.width.round().clamp(1, photo.width - x < photo.height - y ? photo.width - x : photo.height - y);
      final square = img.copyCrop(photo, x: x, y: y, width: side, height: side);
      final small = square.width > photoSide ? img.copyResize(square, width: photoSide, height: photoSide) : square;
      return Uint8List.fromList(img.encodeJpg(small, quality: 85));
    });

/// Where the framed square sits in the picture. The picture ([width] × [height] px) is drawn [zoom] times
/// larger than the smallest size that still covers the [view]-sized square, and moved by [shift] from the
/// centre. Returns the visible square in picture pixels.
Rect visibleArea({required int width, required int height, required double view, required double zoom, required Offset shift}) {
  final base = view / (width < height ? width : height);
  final scale = base * zoom;
  final left = (width / 2) + (-view / 2 - shift.dx) / scale;
  final top = (height / 2) + (-view / 2 - shift.dy) / scale;
  final side = view / scale;
  return Rect.fromLTWH(left, top, side, side);
}

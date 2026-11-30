import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/utils/slip_saver.dart';
import 'slip_card.dart';

/// Share and "Save to gallery" for a token slip, from any screen, without
/// leaving it (D-72).

/// Opens the phone's share options. A provider so tests can replace them.
typedef ShareSlip = Future<void> Function(Uint8List? png, String text, String fileName);

final shareSlipProvider = Provider<ShareSlip>((ref) => (png, text, fileName) async {
      await SharePlus.instance.share(ShareParams(
        text: text,
        files: png == null ? null : [XFile.fromData(png, mimeType: 'image/png', name: fileName)],
      ));
    });

/// One save or share at a time, so a double tap does nothing.
bool _busy = false;

/// The slip card as a PNG picture. It is drawn just off the screen, so the
/// picture is the same wherever Share or Save was pressed.
Future<Uint8List?> _slipPicture(BuildContext context, SlipCard slip) async {
  final key = GlobalKey();
  final width = MediaQuery.sizeOf(context).width - 40;
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -width - 100,
      top: 0,
      width: width,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Material(
            type: MaterialType.transparency,
            child: RepaintBoundary(key: key, child: slip),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    final box = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    final image = await box?.toImage(pixelRatio: 3);
    final data = await image?.toByteData(format: ui.ImageByteFormat.png);
    image?.dispose();
    return data?.buffer.asUint8List();
  } finally {
    entry.remove();
    entry.dispose();
  }
}

Future<void> saveSlip(BuildContext context, WidgetRef ref, SlipCard slip) async {
  if (_busy) return;
  _busy = true;
  final save = ref.read(saveImageProvider);
  try {
    final bytes = await _slipPicture(context, slip);
    if (bytes == null) throw StateError('no slip picture');
    await save(bytes, 'asani-token-${slip.data.label}-${slip.data.date}');
    if (context.mounted) showSnack(context, 'Slip saved to your gallery.');
  } on GalleryDenied {
    if (context.mounted) showSnack(context, 'Allow Asani to save photos, then try again.');
  } catch (e, st) {
    AppLogger.error('Save slip failed', e, st);
    if (context.mounted) showSnack(context, "Couldn't save the slip. Please try again.");
  } finally {
    _busy = false;
  }
}

Future<void> shareSlip(BuildContext context, WidgetRef ref, SlipCard slip) async {
  if (_busy) return;
  _busy = true;
  final share = ref.read(shareSlipProvider);
  try {
    final bytes = await _slipPicture(context, slip);
    final d = slip.data;
    final text = 'Asani token ${d.label} · ${d.doctorName}, ${d.clinicName} · ${Fmt.longDay(d.date)}';
    await share(bytes, text, 'asani-token-${d.label}.png');
  } catch (e, st) {
    AppLogger.error('Share slip failed', e, st);
    if (context.mounted) showSnack(context, "Couldn't share the slip. Please try again.");
  } finally {
    _busy = false;
  }
}

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'fit_photo_screen.dart';
import 'photo_tools.dart';

/// Where a photo comes from.
enum PhotoSource { camera, gallery }

/// A picked photo's picker: swap in tests.
ImagePicker photoPicker = ImagePicker();

/// Camera or gallery, then "Fit your photo". Returns the framed JPEG (or what [onSave] saved),
/// or null when the person gave up. [onSave] saves from the fit screen, so a failure keeps the photo on screen.
Future<Uint8List?> choosePhoto(
  BuildContext context,
  PhotoSource source, {
  required String name,
  Future<void> Function(Uint8List jpeg)? onSave,
}) async {
  while (true) {
    XFile? file;
    try {
      file = await photoPicker.pickImage(
        source: source == PhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 92,
        preferredCameraDevice: CameraDevice.front,
      );
    } on PlatformException catch (e) {
      AppLogger.warn('photo picker: $e');
      if (context.mounted) {
        showSnack(context, source == PhotoSource.camera ? 'Allow camera access in Settings to take a photo.' : 'Allow photo access in Settings to choose a photo.');
      }
      return null;
    }
    if (file == null || !context.mounted) return null;

    final PreparedPhoto prepared;
    try {
      prepared = await preparePicked(await file.readAsBytes());
    } catch (e) {
      AppLogger.warn('photo not usable: $e');
      if (context.mounted) showSnack(context, 'This file is not a photo we can use. Please choose another.');
      return null;
    }
    if (!context.mounted) return null;

    final result = await Navigator.of(context, rootNavigator: true).push<FitResult>(
      // The page under it has the same header and ring, so it only fades.
      PageRouteBuilder(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => FitPhotoScreen(photo: prepared, name: name, onSave: onSave),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: PageBackdrop(child: child)),
      ),
    );
    if (result is FitUse) return result.jpeg;
    if (result is FitRetake) continue;
    return null;
  }
}

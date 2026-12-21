import 'dart:ui' as ui;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/app_exception.dart';
import '../../data/providers.dart';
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
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => FitPhotoScreen(photo: prepared, name: name, onSave: onSave)),
    );
    if (result is FitUse) return result.jpeg;
    if (result is FitRetake) continue;
    return null;
  }
}

/// Change photo (board P17, step 5): a glass sheet with Camera, Gallery and Remove, then the fit screen,
/// then the photo is saved for [patient].
Future<void> changePhoto(BuildContext context, WidgetRef ref, Patient patient) async {
  final hasPhoto = ref.read(photoStampsProvider).value?.containsKey(patient.id) ?? false;
  final choice = await showModalBottomSheet<_Choice>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x59001412),
    elevation: 0,
    builder: (_) => _ChangePhotoSheet(name: patient.name, canRemove: hasPhoto),
  );
  if (choice == null || !context.mounted) return;
  final repo = ref.read(photoRepositoryProvider);

  if (choice == _Choice.remove) {
    try {
      await repo.remove(patient.id);
      if (context.mounted) showSnack(context, 'Photo removed.');
    } catch (e) {
      if (context.mounted) showSnack(context, AppException.messageOf(e));
    }
    return;
  }
  final saved = await choosePhoto(
    context,
    choice == _Choice.camera ? PhotoSource.camera : PhotoSource.gallery,
    name: patient.name,
    onSave: (jpeg) => repo.save(patient.id, jpeg),
  );
  if (saved != null && context.mounted) showSnack(context, 'Photo saved.');
}

enum _Choice { camera, gallery, remove }

class _ChangePhotoSheet extends StatelessWidget {
  const _ChangePhotoSheet({required this.name, required this.canRemove});
  final String name;
  final bool canRemove;

  @override
  Widget build(BuildContext context) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    Widget action(IconData icon, String label, _Choice choice, {Color? bg, Color? fg}) => Expanded(
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            onTap: () => Navigator.pop(context, choice),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.pop(context, choice),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 96),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 62, height: 62, decoration: BoxDecoration(color: bg ?? AppColors.raised, shape: BoxShape.circle), child: Icon(icon, color: fg ?? AppColors.primary, size: 26)),
                  const SizedBox(height: 8),
                  Text(label, style: AppText.labelMedium.copyWith(color: AppColors.onPrimary, fontSize: 12.5, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              decoration: BoxDecoration(
                color: const Color(0xDB00332E),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: AppColors.cream.withValues(alpha: 0.16)),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 44, height: 5, decoration: BoxDecoration(color: AppColors.cream.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 16),
                Text("Change $first's photo", style: AppText.titleMedium.copyWith(color: AppColors.onPrimary, fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 18),
                Row(children: [
                  action(Icons.photo_camera_outlined, 'Camera', _Choice.camera),
                  action(Icons.photo_library_outlined, 'Gallery', _Choice.gallery, bg: AppColors.cream.withValues(alpha: 0.14), fg: AppColors.onPrimary),
                  if (canRemove) action(Icons.delete_outline_rounded, 'Remove', _Choice.remove, bg: const Color(0x29FCA5A5), fg: const Color(0xFFFCA5A5)),
                ]),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.primarySoft),
                  const SizedBox(width: 8),
                  Text("Photos stay in your family's app", style: AppText.labelSmall.copyWith(fontSize: 12, color: AppColors.primarySoft)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

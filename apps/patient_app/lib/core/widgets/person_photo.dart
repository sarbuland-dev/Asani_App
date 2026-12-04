import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

/// A person's photo (D-87, board P17), or their initials until one is added. [radius] 0.5 makes a circle;
/// a smaller value a rounded square (the Family list uses 14 / 48).
class PersonPhoto extends ConsumerWidget {
  const PersonPhoto({
    super.key,
    required this.patientId,
    required this.name,
    this.size = 46,
    this.circle = true,
    this.cornerRadius = 14,
    this.dark = false,
    this.background,
    this.foreground,
  });

  final String patientId;
  final String name;
  final double size;
  final bool circle;
  final double cornerRadius;

  /// Initials on a forest circle (the Self profile) rather than a pale one.
  final bool dark;

  /// Colours of the initials circle, when [dark] does not say enough.
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(photoProvider(patientId)).value;
    final shape = circle ? BoxShape.circle : BoxShape.rectangle;
    final radius = circle ? null : BorderRadius.circular(cornerRadius);
    if (bytes != null) {
      return ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(shape: shape, borderRadius: radius, color: AppColors.cream),
          child: Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
        ),
      );
    }
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: shape, borderRadius: radius, color: background ?? (dark ? AppColors.primary : AppColors.primaryContainer)),
        child: Text(Fmt.initials(name),
            style: AppText.labelMedium.copyWith(color: foreground ?? (dark ? AppColors.onPrimary : AppColors.primary), fontWeight: FontWeight.w700, fontSize: size * 0.3)),
      ),
    );
  }
}

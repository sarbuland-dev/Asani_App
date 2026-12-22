import 'package:flutter/material.dart';

import 'colors.dart';
import 'page_transition.dart';
import 'spacing.dart';
import 'typography.dart';

export 'colors.dart';
export 'page_transition.dart';
export 'spacing.dart';
export 'typography.dart';

/// Marks a theme whose cards have depth: [AppCard] then draws its shadow and a small press movement. Only the patient
/// app's theme has it; the clinic web keeps its flat cards (D-104).
class AppDepth extends ThemeExtension<AppDepth> {
  const AppDepth();

  static bool of(BuildContext context) => Theme.of(context).extension<AppDepth>() != null;

  @override
  AppDepth copyWith() => this;

  @override
  AppDepth lerp(ThemeExtension<AppDepth>? other, double t) => this;
}

/// The app theme. Set [AppColors.dark] first: the colours are read when this runs (D-103).
ThemeData buildAppTheme() {
  final dark = AppColors.dark;
  final buttonFill = AppColors.fill;
  final onButton = AppColors.onFill;
  final scheme = ColorScheme.fromSeed(
    brightness: dark ? Brightness.dark : Brightness.light,
    seedColor: AppColors.primary,
    primary: buttonFill,
    onPrimary: onButton,
    primaryContainer: AppColors.primaryContainer,
    secondary: AppColors.secondary,
    surface: AppColors.surface,
    error: AppColors.danger,
  );
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(dark ? Radii.pill : Radii.button));

  return ThemeData(
    useMaterial3: true,
    pageTransitionsTheme: asaniPageTransitions,
    extensions: const [AppDepth()],
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.scaffold,
    textTheme: AppText.textTheme(),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.scaffold,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: AppText.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: buttonFill,
        foregroundColor: onButton,
        disabledBackgroundColor: AppColors.border,
        // Readable on the grey disabled fill; also colours ButtonSpinner.
        disabledForegroundColor: AppColors.textSecondary,
        minimumSize: const Size.fromHeight(54),
        // Deep forest (D-43): rounded rectangles, not pills.
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(dark ? 999 : 16)),
        textStyle: AppText.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(kMinTap, kMinTap),
        side: BorderSide(color: AppColors.border, width: 1.5),
        shape: buttonShape,
        textStyle: AppText.labelMedium,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(kMinTap, kMinTap),
        shape: buttonShape,
        textStyle: AppText.labelMedium,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.lg),
      hintStyle: AppText.bodyLarge.copyWith(color: AppColors.textSecondary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: BorderSide(color: AppColors.accent, width: 1.6),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? AppColors.raised : AppColors.textPrimary,
      contentTextStyle: AppText.bodyMedium.copyWith(color: dark ? AppColors.textPrimary : AppColors.onPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    ),
    dividerTheme: DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
  );
}

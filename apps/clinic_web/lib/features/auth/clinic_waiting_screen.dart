import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/providers.dart';

/// D-76: a clinic that logs in before the Super Admin pressed "Create clinic".
/// Nothing else works until then; the router leaves by itself once it opens.
class ClinicWaitingScreen extends ConsumerWidget {
  const ClinicWaitingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final clinicId = user?.clinicId;
    final name = clinicId == null ? null : ref.watch(clinicProvider(clinicId))?.clinic.name;
    return ClinicThemed(
      child: Scaffold(
        backgroundColor: ClinicColors.page,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Panel(
                radius: ClinicRadii.dialog,
                padding: const EdgeInsets.all(Gap.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  const Center(child: AsaniLogoTile(size: 64)),
                  const SizedBox(height: Gap.lg),
                  Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(color: LightColors.successContainer, shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded, size: 32, color: LightColors.successText),
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  Semantics(header: true, child: Text('Your password is set', textAlign: TextAlign.center, style: AppText.titleLarge)),
                  const SizedBox(height: Gap.sm),
                  Text(
                    'Your clinic will open when the Asani team finishes setup. This page then moves on by itself. You can also close it and log in later with your email and password.',
                    textAlign: TextAlign.center,
                    style: AppText.bodyLarge,
                  ),
                  const SizedBox(height: Gap.md),
                  Text([?name, ?user?.email].join(' · '),
                      textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(color: LightColors.textSecondary)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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
                  Text('Password saved', textAlign: TextAlign.center, style: AppText.titleLarge),
                  const SizedBox(height: Gap.sm),
                  Text(
                    'Your clinic will open when the Asani team finishes setup. This page then moves on by itself.',
                    textAlign: TextAlign.center,
                    style: AppText.bodyLarge,
                  ),
                  const SizedBox(height: Gap.md),
                  Text([?name, ?user?.email].join(' · '),
                      textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: Gap.xl),
                  OutlinedButton(onPressed: () => ref.read(repositoryProvider).signOut(), child: const Text('Log out')),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

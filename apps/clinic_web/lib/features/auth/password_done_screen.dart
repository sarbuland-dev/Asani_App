import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/providers.dart';

/// D-89: after a clinic (or the Super Admin) chose a NEW password from a reset email, this screen says
/// it is set. The browser was signed out first, so the receptionist logs in again with the new password.
class PasswordDoneScreen extends ConsumerWidget {
  const PasswordDoneScreen({super.key});

  void _logIn(BuildContext context, WidgetRef ref) {
    final admin = ref.read(passwordDoneProvider)?.where == 'admin';
    ref.read(passwordDoneProvider.notifier).clear();
    context.go(admin ? '/admin/login' : '/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ClinicThemed(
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
                    Semantics(header: true, child: Text('Your new password is set', textAlign: TextAlign.center, style: AppText.titleLarge)),
                    const SizedBox(height: Gap.sm),
                    Text('Log in again with your new password.', textAlign: TextAlign.center, style: AppText.bodyLarge),
                    const SizedBox(height: Gap.xl),
                    FilledButton(onPressed: () => _logIn(context, ref), child: const Text('Log in')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

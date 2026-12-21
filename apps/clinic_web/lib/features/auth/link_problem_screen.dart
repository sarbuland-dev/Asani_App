import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/providers.dart';

/// D-79: an email link failed in a browser that is already signed in. Without
/// this page the person only saw their own dashboard, as if the link had led
/// there.
class LinkProblemScreen extends ConsumerWidget {
  const LinkProblemScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(currentUserProvider)?.email ?? '';
    return ClinicThemed(
      child: Scaffold(
        backgroundColor: ClinicColors.page,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Panel(
                radius: ClinicRadii.dialog,
                padding: const EdgeInsets.all(Gap.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  const Center(child: Icon(Icons.link_off_rounded, size: 48, color: LightColors.danger)),
                  const SizedBox(height: Gap.lg),
                  Text("This email link didn't work", textAlign: TextAlign.center, style: AppText.titleLarge),
                  const SizedBox(height: Gap.sm),
                  Text('It has expired or was already used. A link works only once. No password was changed.',
                      textAlign: TextAlign.center, style: AppText.bodyLarge),
                  const SizedBox(height: Gap.md),
                  NoteBox('This browser is signed in as $email. To open a clinic\'s link, first log out, or use a private window.'),
                  const SizedBox(height: Gap.xl),
                  FilledButton(
                    onPressed: () => ref.read(emailLinkProblemProvider.notifier).dismiss(),
                    child: const Text('Stay signed in'),
                  ),
                  const SizedBox(height: Gap.sm),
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

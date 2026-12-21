import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/email_link.dart';
import '../../core/widgets/clinic_kit.dart';
import '../../data/providers.dart';

/// D-81: where an invite or password email leads. The one-time link is used only
/// when the person presses Continue, so a mail app or checker that merely opens
/// the page cannot use it up.
class ConfirmLinkScreen extends ConsumerStatefulWidget {
  const ConfirmLinkScreen({super.key});

  @override
  ConsumerState<ConfirmLinkScreen> createState() => _ConfirmLinkScreenState();
}

class _ConfirmLinkScreenState extends ConsumerState<ConfirmLinkScreen> {
  bool _opening = false;
  String? _error;

  Future<void> _continue(EmailLink link) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    final waiting = ref.read(pendingEmailLinkProvider.notifier);
    try {
      await ref.read(repositoryProvider).openEmailLink(link.type!, link.tokenHash!);
      waiting.done(); // the router moves on to Set password
    } catch (e) {
      if (mounted) {
        setState(() {
          _opening = false;
          _error = AppException.messageOf(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = ref.watch(pendingEmailLinkProvider);
    final signedIn = ref.watch(currentUserProvider)?.email;
    if (link == null) return const SizedBox.shrink();
    final invite = link.type == 'invite';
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
                  Text(invite ? 'Welcome to Asani' : 'Set a new password', textAlign: TextAlign.center, style: AppText.titleLarge),
                  const SizedBox(height: Gap.sm),
                  Text(
                    'Press Continue on the computer you will use for your clinic. The next page asks for your password.',
                    textAlign: TextAlign.center,
                    style: AppText.bodyLarge,
                  ),
                  if (signedIn != null) ...[
                    const SizedBox(height: Gap.md),
                    NoteBox('This browser is signed in as $signedIn. Continue signs it out. To stay signed in, open the email link in a private window.'),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: Gap.md),
                    NoteBox.error(_error!, icon: Icons.error_outline_rounded),
                  ],
                  const SizedBox(height: Gap.xl),
                  FilledButton(
                    onPressed: _opening ? null : () => _continue(link),
                    child: BusyLabel(busy: _opening, busyText: 'Opening…', color: LightColors.textSecondary, child: const Text('Continue')),
                  ),
                  signedIn == null
                      ? TextButton(onPressed: _opening ? null : () => ref.read(pendingEmailLinkProvider.notifier).done(), child: const Text('Go to log in'))
                      : CancelButton(onPressed: _opening ? null : () => ref.read(pendingEmailLinkProvider.notifier).done()),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

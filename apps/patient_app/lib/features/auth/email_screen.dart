import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/errors/app_exception.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:asani_core/asani_core.dart';
import '../../data/providers.dart';
import 'login_envelope.dart';
import 'login_stage.dart';

/// S-02: "Continue with email" (PRD F-01, D-52; board P10, D-109). A 6-digit code is emailed; no password, no link.
/// The envelope closes and flies off when the code is asked for.
class EmailScreen extends ConsumerStatefulWidget {
  const EmailScreen({super.key});

  @override
  ConsumerState<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends ConsumerState<EmailScreen> with TickerProviderStateMixin {
  final _controller = TextEditingController();
  late final _clock = AnimationController.unbounded(vsync: this);

  /// The flap: open on arrival, closed when the code is asked for.
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  /// The closed envelope flies off to the right once the code is on its way.
  late final _fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  bool _sending = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _clock.stop();
      _open.value = 1;
    } else if (!_clock.isAnimating) {
      _clock.animateTo(36000, duration: const Duration(hours: 10), curve: Curves.linear);
      unawaited(playQuiet(_open.forward()));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _clock.dispose();
    _open.dispose();
    _fly.dispose();
    super.dispose();
  }

  bool get _valid => EmailUtils.isValid(_controller.text);

  Future<void> _send() async {
    if (_sending || _controller.text.trim().isEmpty) return;
    if (!_valid) {
      setState(() => _error = AppException.invalidEmail.message);
      return;
    }
    final still = Motion.reduced(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    if (!still) unawaited(playQuiet(_open.animateBack(0, duration: const Duration(milliseconds: 300))));
    try {
      await ref.read(authRepositoryProvider).sendEmailOtp(_controller.text);
      if (!mounted) return;
      if (!still) {
        // Closed first, then away.
        if (_open.isAnimating) await playQuiet(_open.animateBack(0, duration: const Duration(milliseconds: 160)));
        if (!mounted) return;
        await playQuiet(_fly.forward());
      }
      if (mounted) context.go('/login/otp');
    } catch (e) {
      if (mounted) {
        setState(() => _error = AppException.messageOf(e));
        unawaited(playQuiet(_open.forward()));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kStatusBarLight,
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: FillScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Board P10: the green top with the envelope; smaller while the keyboard is up.
              LoginHero(
                small: MediaQuery.viewInsetsOf(context).bottom > 0,
                height: height,
                title: 'Welcome to Asani',
                subtitle: const Text('Book your clinic token without the long wait.'),
                envelope: (scale) => EnvelopePainter(
                  scale: scale,
                  repaint: Listenable.merge([_clock, _open, _fly]),
                  clock: () => _clock.value,
                  state: () {
                    final f = _fly.value;
                    return EnvelopeState(
                        open: LineKit.io(_open.value), shift: Offset(330 * f * f, -70 * f), turn: 14 * f, opacity: 1 - f);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Email', style: AppText.labelMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
                    const SizedBox(height: Gap.sm),
                    TextField(
                      controller: _controller,
                      enabled: !_sending,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.email],
                      style: AppText.titleMedium.copyWith(fontSize: 17),
                      decoration: InputDecoration(
                        hintText: 'name@example.com',
                        prefixIcon: Icon(Icons.mail_outline_rounded, color: AppColors.accent),
                        errorText: _error,
                      ),
                      onChanged: (_) => setState(() => _error = null),
                      onSubmitted: (_) => _send(),
                    ),
                    if (_error == null) ...[
                      const SizedBox(height: Gap.sm),
                      Text("We'll send a 6-digit code to your email.",
                          style: AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.textSecondary)),
                    ],
                    if (Env.isDemo) ...[
                      const SizedBox(height: Gap.md),
                      const DemoNote(text: 'Demo mode: any email works and the code is 123456. Use phone 300 1234567 in your profile to see a sample family.'),
                    ],
                  ],
                ),
              ),
              // Not a plain Spacer: a text field reports its height a pixel short.
              const Expanded(child: SizedBox(height: 4)),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xl),
                  child: FilledButton(
                    // Keeps its colour while it works; a second press does nothing.
                    onPressed: _sending ? () {} : (_controller.text.trim().isNotEmpty ? _send : null),
                    child: _sending
                        ? const BusyLabel('Sending…')
                        : const Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(child: Text('Continue with email', overflow: TextOverflow.ellipsis)),
                            SizedBox(width: Gap.xs),
                            Icon(Icons.chevron_right_rounded),
                          ]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Demo builds only. Cream, not blue: blue is kept for "Your turn" (D-43).
class DemoNote extends StatelessWidget {
  const DemoNote({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Gap.md),
        decoration: BoxDecoration(color: AppColors.muted, borderRadius: BorderRadius.circular(Radii.button)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: AppColors.accent),
            const SizedBox(width: Gap.sm),
            Expanded(child: Text(text, style: AppText.bodyMedium.copyWith(color: AppColors.textPrimary))),
          ],
        ),
      );
}

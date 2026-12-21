import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/errors/app_exception.dart';
import '../../core/widgets/clinic_kit.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'login_art.dart';

/// W-01 Login: email + password, forgot password (§5.3). With [admin] it is the
/// Super Admin's password-only login, reached only through /admin (D-77).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.admin = false});
  final bool admin;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _obscure = true;
  bool get _admin => widget.admin;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Release the text field first; on web the next click would otherwise
      // only blur the hidden input and get lost.
      FocusManager.instance.primaryFocus?.unfocus();
      final account = await ref.read(repositoryProvider).signIn(_admin ? Env.adminEmail : _email.text, _password.text);
      if (!_admin && account.role == UserRole.superAdmin) {
        // The clinic page never opens the admin side; that has its own sign-in at /admin.
        await ref.read(repositoryProvider).signOut();
        throw const AppException('wrong-login', 'This is not a clinic login. Super Admin signs in at /admin.');
      }
      // The router sends each role to its home page.
    } catch (e) {
      if (mounted) {
        // There is no email to be wrong in the admin login.
        final wrong = _admin && e is AppException && e.code == AppException.wrongLogin.code;
        setState(() => _error = wrong ? 'Wrong password.' : AppException.messageOf(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => ClinicThemed(child: _ResetDialog(email: _email.text.trim())),
    );
    if (sent == true && mounted) showSnack(context, "If this email is registered, you'll get a link.");
  }

  /// D-76: the reset link goes only to the admin's own inbox.
  Future<void> _forgotAdmin() async {
    final email = Env.adminEmail;
    final at = email.indexOf('@');
    final hidden = '${email.substring(0, at < 2 ? at : 2)}•••${email.substring(at)}';
    final ok = await confirmDialog(context,
        title: 'Reset the admin password?', message: "We'll email a link to $hidden to set a new password.", confirmLabel: 'Send link');
    if (!ok || !mounted) return;
    try {
      await ref.read(repositoryProvider).sendPasswordReset(email);
      if (mounted) showSnack(context, 'Check the admin inbox for the reset link.');
    } catch (e) {
      if (mounted) setState(() => _error = AppException.messageOf(e));
    }
  }

  /// Below this width only the card is shown.
  static const _wide = 1180.0;

  @override
  Widget build(BuildContext context) => ClinicThemed(
        child: Scaffold(
          backgroundColor: LightColors.background,
          body: LayoutBuilder(builder: (context, c) {
            if (c.maxWidth < _wide) {
              return Stack(children: [
                const Positioned(left: 0, right: 0, top: 0, height: 320, child: DecoratedBox(decoration: BoxDecoration(gradient: ClinicColors.heroGradient))),
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 470), child: _card()),
                  ),
                ),
              ]);
            }
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: Stack(children: [
                  const Positioned(left: 0, right: 0, top: 0, height: 470, child: HeroBlock(radius: 0, padding: EdgeInsets.zero, child: SizedBox.expand())),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(80, 44, 80, 32),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(
                            height: 466,
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: _copy()),
                              if (c.maxWidth >= 1360) const Padding(padding: EdgeInsets.only(top: 16), child: LoginArt()),
                            ]),
                          ),
                          _features(),
                        ]),
                      ),
                      const SizedBox(width: 40),
                      SizedBox(width: 440, child: _card()),
                    ]),
                  ),
                ]),
              ),
            );
          }),
        ),
      );

  Widget _copy() => Padding(
        padding: const EdgeInsets.only(top: 20, right: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const AsaniMark(size: 76, color: AppColors.cream),
          Row(children: [
            Text('asani', style: AppText.displaySmall.copyWith(fontSize: 34, fontWeight: FontWeight.w800, color: AppColors.onPrimary)),
            const SizedBox(width: 10),
            const CChip('for clinics', fg: AppColors.onPrimaryMuted, bg: AppColors.primaryMid),
          ]),
          const SizedBox(height: 28),
          Text.rich(
            const TextSpan(text: 'Run your queue calmly.\n', children: [TextSpan(text: 'Patients wait at home.', style: TextStyle(color: AppColors.primarySoft))]),
            style: AppText.displaySmall.copyWith(fontSize: 32, fontWeight: FontWeight.w800, color: AppColors.onPrimary, height: 1.2),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Text('App bookings and walk-ins in one list. Press Next, and Asani tells the right patients when their turn is near.',
                style: AppText.bodyLarge.copyWith(fontSize: 15, color: AppColors.onPrimaryMuted, height: 1.6)),
          ),
        ]),
      );

  Widget _card() => Container(
        padding: const EdgeInsets.fromLTRB(40, 36, 40, 30),
        decoration: BoxDecoration(
          color: LightColors.surface,
          borderRadius: BorderRadius.circular(32),
          boxShadow: [BoxShadow(color: AppColors.primaryDeep.withValues(alpha: 0.22), blurRadius: 60, offset: const Offset(0, 26))],
        ),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text.rich(
              const TextSpan(text: 'Welcome to ', children: [TextSpan(text: 'asani', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800))]),
              style: AppText.titleMedium.copyWith(color: LightColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Text(_admin ? 'Super Admin' : 'Log in', style: AppText.displayLarge.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Text(_admin ? 'Enter the admin password.' : 'Use the clinic email and password you set from the invite email.',
                style: AppText.bodyMedium),
            const SizedBox(height: 22),
            if (ref.watch(emailLinkProblemProvider)) ...[
              const NoteBox.error(
                  'That email link has expired or was already used. Use "Forgot password?", or ask the Asani team to send it again.',
                  icon: Icons.link_off_rounded),
              const SizedBox(height: 16),
            ],
            if (!_admin) ...[
            LabeledField(
              'Clinic email',
              child: TextFormField(
                controller: _email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(hintText: 'name@clinic.com', prefixIcon: Icon(Icons.mail_outline_rounded, color: AppColors.primary, size: 20)),
                validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
                onFieldSubmitted: (_) => _login(),
              ),
            ),
            const SizedBox(height: 16),
            ],
            LabeledField(
              'Password',
              child: TextFormField(
                controller: _password,
                autofocus: _admin,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  hintText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.primary, size: 20),
                  suffixIcon: TextButton(onPressed: () => setState(() => _obscure = !_obscure), child: Text(_obscure ? 'Show' : 'Hide')),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                onFieldSubmitted: (_) => _login(),
              ),
            ),
            Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: _admin ? _forgotAdmin : _forgot, child: const Text('Forgot password?'))),
            const SizedBox(height: 10),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _busy ? null : _login,
                style: FilledButton.styleFrom(
                  textStyle: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700),
                  disabledBackgroundColor: AppColors.primary,
                  disabledForegroundColor: AppColors.onPrimary,
                ),
                child: BusyLabel(busy: _busy, busyText: 'Logging in…', child: const Text('Log in')),
              ),
            ),
            if (_error != null) ...[const SizedBox(height: 14), NoteBox.error(_error!, icon: Icons.error_outline_rounded)],
            const SizedBox(height: 18),
            const Divider(color: AppColors.cream),
            const SizedBox(height: 14),
            Text(
                _admin
                    ? 'Stays logged in on this browser until you log out.'
                    : 'New clinic? The Asani team sets up your clinic and sends the invite email.\nStays logged in on this browser until you log out.',
                style: AppText.bodyMedium.copyWith(fontSize: 13)),
          ]),
        ),
      );

  Widget _features() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
          Text('What you can do here', style: ClinicText.cardTitle),
          Text('Everything the reception needs, on one screen.', style: AppText.bodyMedium.copyWith(fontSize: 13)),
        ]),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _feature('1', 'Queue board', 'Press Next. Patients get told when their turn is near.', Icons.confirmation_number_outlined),
            const SizedBox(width: 16),
            _feature('2', 'Check in by code', 'Type A-11 and see the same slip the patient has.', Icons.how_to_reg_outlined),
            const SizedBox(width: 16),
            _feature('3', 'Follow-ups', 'Patients get a reminder the day before and on the day.', Icons.event_repeat_rounded, lime: true),
          ]),
        ),
      ]);

  Widget _feature(String number, String title, String text, IconData icon, {bool lime = false}) => Expanded(
        child: Panel(
          padding: EdgeInsets.zero,
          radius: ClinicRadii.hero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: 100,
              color: lime ? ClinicColors.limeTint : (number == '1' ? AppColors.navy : AppColors.cream),
              child: Icon(icon, size: 40, color: lime ? ClinicColors.limeText : (number == '1' ? AppColors.cream : AppColors.primary)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: lime ? ClinicColors.lime : AppColors.primary, borderRadius: BorderRadius.circular(7)),
                    child: Text(number,
                        style: AppText.labelSmall.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: lime ? ClinicColors.limeInk : AppColors.onPrimary)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(title, style: AppText.titleSmall.copyWith(fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 6),
                Text(text, style: AppText.bodyMedium.copyWith(fontSize: 13)),
              ]),
            ),
          ]),
        ),
      );
}

/// "Forgot password?" for a clinic. Stays open, with the reason, when nothing
/// was sent (no email typed, no connection, too many tries) (D-80).
class _ResetDialog extends ConsumerStatefulWidget {
  const _ResetDialog({required this.email});
  final String email;

  @override
  ConsumerState<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends ConsumerState<_ResetDialog> {
  late final _email = TextEditingController(text: widget.email);
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter the clinic email.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(repositoryProvider).sendPasswordReset(email);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = AppException.messageOf(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: 'Enter your clinic email',
        subtitle: "We'll send you a link to set a new password.",
        width: 440,
        actions: [
          CancelButton(onPressed: () => Navigator.pop(context)),
          FilledButton(onPressed: _sending ? null : _send, child: Text(_sending ? 'Sending…' : 'Send link')),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(hintText: 'name@clinic.com'),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 8),
          Text('Use the email you log in with.', style: ClinicText.small),
          if (_error != null) ...[const SizedBox(height: 12), NoteBox.error(_error!, icon: Icons.error_outline_rounded)],
        ]),
      );
}

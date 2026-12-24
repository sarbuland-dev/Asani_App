import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/errors/app_exception.dart';
import 'package:asani_ui/asani_ui.dart';
import '../../data/demo/demo_backend.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../../core/router/reveal.dart';
import 'email_screen.dart';
import 'login_envelope.dart';
import 'login_stage.dart';

/// S-03: 6-digit email code (D-52), accepted for 1 minute (D-78), resend after 60 s (PRD F-01). Board P10 (D-109): the
/// envelope brings the code, the line writes the logo while the code is checked and becomes a tick when it was right.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> with TickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  static const _maxResends = 3;
  int _secondsLeft = 60;
  int _resendCount = 0;

  /// True from the Verify press until the app has moved to the next page: the line keeps writing the logo, so there is
  /// never a still screen (D-72).
  bool _verifying = false;
  bool _slow = false;
  Timer? _slowTimer;
  static const _slowAfter = Duration(seconds: 8);
  bool _resending = false;
  String? _error;

  /// The refused code, shown in red until the next digit is typed.
  String? _wrong;

  /// The code was right: the tick is drawn, then the router opens the next page.
  bool _right = false;

  late final _clock = AnimationController.unbounded(vsync: this);
  late final _arrive = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final _go = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700), reverseDuration: const Duration(milliseconds: 1300));
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1650));
  late final _end = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200), upperBound: 3.2);
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 500), value: 1);
  final _boxes = GlobalKey(), _stage = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _clock.stop();
      _arrive.value = 1;
    } else if (!_clock.isAnimating) {
      _clock.animateTo(36000, duration: const Duration(hours: 10), curve: Curves.linear);
      unawaited(playQuiet(_arrive.forward()));
    }
  }

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) t.cancel();
      if (mounted) setState(() => _secondsLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _slowTimer?.cancel();
    _controller.dispose();
    _focus.dispose();
    for (final c in [_clock, _arrive, _go, _loop, _end, _shake]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _email => ref.read(authStateProvider).value?.pendingEmail;

  Future<void> _verify() async {
    final email = _email;
    if (_controller.text.length != 6 || _verifying || email == null) return;
    _focus.unfocus();
    ref.read(loginEndingProvider.notifier).hold();
    setState(() {
      _verifying = true;
      _error = null;
    });
    if (!Motion.reduced(context)) {
      unawaited(playQuiet(_go.forward(from: 0)).then((_) {
        if (mounted && _verifying && _go.isCompleted && !_right) unawaited(playQuiet(_loop.repeat()));
      }));
    }
    try {
      await ref.read(authRepositoryProvider).verifyEmailOtp(email, _controller.text);
      // The code was right. The account is still loading; the router leaves
      // this screen when the next page is ready.
      if (mounted) {
        _slowTimer = Timer(_slowAfter, () {
          if (mounted && _verifying && !_right) setState(() => _slow = true);
        });
        _ready(ref.read(authStateProvider).value?.status);
      }
    } catch (e) {
      if (mounted) await _stopVerifying(AppException.messageOf(e));
    }
  }

  /// The account is loaded: finish the logo, turn it into a tick, and open the next page through it.
  Future<void> _ready(AuthStatus? status) async {
    if (!_verifying || _right || (status != AuthStatus.signedIn && status != AuthStatus.needsProfile)) return;
    _slowTimer?.cancel();
    setState(() {
      _right = true;
      _slow = false;
    });
    if (!Motion.reduced(context)) {
      await _landed();
      if (!mounted) return;
      if (_loop.value > 0) await playQuiet(_loop.animateTo(1, duration: const Duration(milliseconds: 300)));
      if (!mounted) return;
      unawaited(playQuiet(_end.forward()));
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      if (!mounted) return;
      final size = MediaQuery.sizeOf(context), s = LoginStagePainter.scaleFor(size);
      PageReveal.tick(_center(size, s), s);
    }
    ref.read(loginEndingProvider.notifier).release();
  }

  /// Waits until the line has reached the logo.
  Future<void> _landed() async {
    while (mounted && _go.isAnimating) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  Future<void> _stopVerifying(String error) async {
    _slowTimer?.cancel();
    if (!Motion.reduced(context)) {
      await _landed();
      if (!mounted) return;
      _loop.stop();
      _loop.value = 1;
      // The line runs back into the boxes.
      await playQuiet(_go.reverse());
      if (!mounted) return;
      unawaited(playQuiet(_shake.forward(from: 0)));
    }
    ref.read(loginEndingProvider.notifier).release();
    _loop.value = 0;
    _wrong = _controller.text;
    _controller.clear();
    setState(() {
      _verifying = false;
      _slow = false;
      _error = error;
    });
    _focus.requestFocus();
  }

  /// The boxes on the stage, and the middle of the round place under them.
  Rect? _row() {
    final box = _boxes.currentContext?.findRenderObject(), base = _stage.currentContext?.findRenderObject();
    if (box is! RenderBox || base is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: base) & box.size;
  }

  Offset _center(Size size, double s) {
    final row = _row();
    final full = MediaQuery.sizeOf(context).height;
    final y = (row?.center.dy ?? 313) + 222 * s;
    return Offset(size.width / 2, y.clamp(0, full - 130 * s));
  }

  Future<void> _resend() async {
    final email = _email;
    if (email == null || _resending || _resendCount >= _maxResends) return;
    setState(() => _resending = true);
    try {
      await ref.read(authRepositoryProvider).sendEmailOtp(email);
      if (!mounted) return;
      _controller.clear();
      setState(() {
        _resendCount++;
        _error = null;
      });
      showSnack(context, 'A new code has been sent.');
      _startTimer();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.messageOf(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _changeEmail() {
    ref.read(authRepositoryProvider).cancelLogin();
    context.go('/login/email');
  }

  @override
  Widget build(BuildContext context) {
    // Back to "code sent" while waiting means this login was refused (a clinic
    // or admin email): stop the line instead of writing for ever.
    ref.listen(authStateProvider, (_, next) {
      if (_verifying && _slowTimer != null && next.value?.status == AuthStatus.codeSent) {
        unawaited(_stopVerifying("This email can't be used in the patient app. Use another email."));
      } else {
        unawaited(_ready(next.value?.status));
      }
    });
    final email = ref.watch(authStateProvider).value?.pendingEmail;
    final code = _controller.text.isEmpty && _wrong != null ? _wrong! : _controller.text;
    final still = Motion.reduced(context);
    // The boxes and the texts step back while the line works.
    final hidden = _verifying && !still;
    Widget away(Widget child) => AnimatedOpacity(
          opacity: hidden ? 0 : 1,
          duration: still ? Duration.zero : const Duration(milliseconds: 250),
          child: child,
        );
    final (title, line) = _right
        ? ("You're in", 'Your email is confirmed.')
        : _verifying
            ? ('Checking your code', 'This takes a moment.')
            : (_error != null ? "Let's try again" : 'Enter the code', null);
    final muted = AppText.bodyLarge.copyWith(fontSize: 14.5, color: AppColors.onPrimaryMuted);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kStatusBarLight,
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: Stack(key: _stage, fit: StackFit.expand, clipBehavior: Clip.none, children: [
          FillScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LoginHero(
                  small: true,
                  height: MediaQuery.sizeOf(context).height,
                  title: title,
                  onBack: _verifying ? () {} : _changeEmail,
                  subtitle: line != null
                      ? Padding(padding: const EdgeInsets.symmetric(vertical: Gap.sm), child: Text(line, style: muted))
                      : Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('Sent to', style: muted),
                            const SizedBox(width: 4),
                            Text(email ?? '', style: muted.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700)),
                            Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: Text('·', style: muted)),
                            InkWell(
                              onTap: _changeEmail,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                                child: Text('Change',
                                    style: muted.copyWith(
                                        color: AppColors.onPrimary, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: AppColors.onPrimary)),
                              ),
                            ),
                          ],
                        ),
                  envelope: (scale) => EnvelopePainter(
                    scale: scale,
                    repaint: Listenable.merge([_clock, _arrive, _end]),
                    clock: () => _clock.value,
                    state: () {
                      final b = LineKit.out(LineKit.seg(_arrive.value, 0, 0.55));
                      return EnvelopeState(
                        open: LineKit.io(LineKit.seg(_arrive.value, 0.55, 1)),
                        shift: Offset(-240 * (1 - b), -20 * (1 - b)),
                        turn: -10 * (1 - b),
                        opacity: b,
                        digits: code,
                        tick: LineKit.seg(_end.value, 1, 1.4),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, 22, Gap.xl, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // One hidden field drives six boxes; supports one-time-code autofill.
                    AnimatedBuilder(
                      animation: _shake,
                      builder: (context, child) => Transform.translate(
                          offset: Offset(_shake.value >= 1 ? 0 : 7 * math.sin(_shake.value * 19) * (1 - _shake.value), 0), child: child),
                      child: Stack(
                        key: _boxes,
                        children: [
                          Opacity(
                            opacity: hidden ? 0 : 1,
                            child: Row(
                              children: [
                                for (var i = 0; i < 6; i++) ...[
                                  Expanded(child: _box(i < code.length ? code[i] : '', i == _controller.text.length && _focus.hasFocus && _error == null)),
                                  if (i < 5) const SizedBox(width: Gap.sm),
                                ],
                              ],
                            ),
                          ),
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0.01,
                              child: TextField(
                                controller: _controller,
                                focusNode: _focus,
                                enabled: !_verifying,
                                autofocus: true,
                                keyboardType: TextInputType.number,
                                autofillHints: const [AutofillHints.oneTimeCode],
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                                showCursor: false,
                                decoration: const InputDecoration(border: InputBorder.none, filled: false),
                                // No auto-submit: the person presses Verify (D-72).
                                onChanged: (_) => setState(() {
                                  _error = null;
                                  _wrong = null;
                                }),
                                onSubmitted: (_) => _verify(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Semantics(
                          liveRegion: true, child: Text(_error!, style: AppText.bodyMedium.copyWith(fontSize: 14, color: AppColors.dangerText))),
                    ],
                    const SizedBox(height: 14),
                    away(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _secondsLeft > 0
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                    child: Text("Didn't get it? Resend in ",
                                        style: AppText.bodyLarge.copyWith(fontSize: 14, color: AppColors.textSecondary))),
                                Text('0:${_secondsLeft.toString().padLeft(2, '0')}',
                                    style: AppText.labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
                              ],
                            )
                          : _resendCount >= _maxResends
                              ? Text('Resend limit reached. Please try again later.', style: AppText.bodyMedium)
                              : TextButton.icon(
                                  onPressed: _resending || _verifying ? null : _resend,
                                  icon: _resending ? const AsaniLoader(size: 20) : const Icon(Icons.refresh_rounded, size: 20),
                                  label: Text(_resending ? 'Sending…' : 'Resend code'),
                                ),
                      const SizedBox(height: Gap.sm),
                      Text('Check your spam folder too.', style: AppText.bodyMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
                      if (Env.isDemo) ...[
                        const SizedBox(height: Gap.md),
                        const DemoNote(text: 'Demo mode: the code is ${DemoBackend.demoOtp}.'),
                      ],
                    ])),
                  ]),
                ),
                const Expanded(child: SizedBox(height: 4)),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xl),
                    child: _slow
                        ? Text('This is taking longer than usual. Check your internet connection.',
                            textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(color: AppColors.textSecondary))
                        : away(FilledButton(
                            // A second press does nothing.
                            onPressed: _verifying ? () {} : (_controller.text.length == 6 ? _verify : null),
                            child: _verifying
                                ? const BusyLabel('Checking…')
                                : const Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text('Verify'),
                                    SizedBox(width: Gap.xs),
                                    Icon(Icons.chevron_right_rounded),
                                  ]),
                          )),
                  ),
                ),
              ],
            ),
          ),
          if (hidden)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: LoginStagePainter(go: _go, loop: _loop, end: _end, boxes: _row, center: _center)),
              ),
            ),
        ]),
      ),
    );
  }

  /// Board P10: cream boxes; the next one has a green edge; red edges after a wrong code.
  Widget _box(String digit, bool active) {
    final error = _error != null;
    return Container(
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? AppColors.surface : AppColors.muted,
        borderRadius: BorderRadius.circular(14),
        border: error ? Border.all(color: AppColors.danger, width: 2) : (active ? Border.all(color: AppColors.accent, width: 2) : null),
      ),
      child: Text(digit, style: AppText.titleLarge.copyWith(fontSize: 24)),
    );
  }
}

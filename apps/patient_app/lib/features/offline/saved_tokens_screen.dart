import 'dart:async';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../token/slip_card.dart';
import 'offline_line.dart';
import 'offline_parts.dart';

/// Board P16: what a signed-in patient sees on opening the app without internet (D-74, D-109). The line is broken and
/// the saved token hangs on it: no queue numbers, no booking, no cancelling, no bottom bar. When the internet is back
/// the line joins, writes the logo, and Home opens by itself.
class SavedTokensScreen extends ConsumerStatefulWidget {
  const SavedTokensScreen({super.key});

  @override
  ConsumerState<SavedTokensScreen> createState() => _SavedTokensScreenState();
}

class _SavedTokensScreenState extends ConsumerState<SavedTokensScreen> with TickerProviderStateMixin {
  /// Long enough for the person to see that something was tried.
  static const _shortest = Duration(milliseconds: 1400);
  late final _clock = AnimationController.unbounded(vsync: this);
  late final _pull = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), reverseDuration: const Duration(milliseconds: 450));
  late final _swap = AnimationController(vsync: this, duration: const Duration(milliseconds: 700), value: 1);

  /// Seconds since the internet came back.
  late final _end = AnimationController(vsync: this, duration: const Duration(milliseconds: 3800), upperBound: 3.8);
  bool _trying = false;
  bool _still = false;
  bool _back = false;
  Timer? _stillTimer;
  String? _picked, _before;

  /// What was saved, kept for the ending: the provider is empty once the person is online.
  List<SlipData> _slips = const [];
  String? _updated;
  (Size, double)? _stage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.animateTo(36000, duration: const Duration(hours: 10), curve: Curves.linear);
    }
  }

  @override
  void dispose() {
    _stillTimer?.cancel();
    for (final c in [_clock, _pull, _swap, _end]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _tryAgain() async {
    if (_trying || _back) return;
    _stillTimer?.cancel();
    setState(() {
      _trying = true;
      _still = false;
    });
    if (!Motion.reduced(context)) unawaited(_pull.forward());
    final auth = ref.read(authRepositoryProvider);
    try {
      await Future.wait([auth.retryAccount(), Future<void>.delayed(_shortest)]);
    } catch (e, st) {
      AppLogger.error('Try again failed', e, st);
    }
    if (!mounted || _back) return;
    final still = auth.current.status == AuthStatus.offline;
    setState(() {
      _trying = false;
      _still = still;
    });
    unawaited(_pull.reverse());
    if (still) {
      _stillTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _still = false);
      });
    }
  }

  /// The internet is back: play the ending, then let the router open Home.
  Future<void> _online() async {
    if (_back) return;
    setState(() {
      _back = true;
      _trying = false;
      _still = false;
    });
    if (!Motion.reduced(context)) await _end.forward().orCancel.catchError((_) {});
    if (mounted) ref.read(offlineEndingProvider.notifier).finish();
  }

  void _pick(SlipData s, SlipData now) {
    if (s.tokenId == now.tokenId) return;
    setState(() {
      _before = now.tokenId;
      _picked = s.tokenId;
    });
    Motion.reduced(context) ? _swap.value = 1 : unawaited(_swap.forward(from: 0));
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedTokensProvider);
    final auth = ref.watch(authStateProvider).value?.status;
    if (auth == AuthStatus.signedIn && !_back) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_online());
      });
    }
    final today = dayKey(pktNow());
    if (!_back && saved.hasValue && auth == AuthStatus.offline) {
      _slips = saved.value?.from(today) ?? const [];
      _updated = saved.value == null ? null : updatedLabel(saved.value!.updatedAt);
    }
    final front = _slips.where((s) => s.tokenId == _picked).firstOrNull ?? _slips.firstOrNull;
    final back = _slips.where((s) => s.tokenId == _before && s != front).firstOrNull ?? _slips.where((s) => s != front).firstOrNull;
    final tomorrow = dayKey(parseDayKey(today).add(const Duration(days: 1)));
    String day(SlipData s) => s.date == today ? 'Today' : (s.date == tomorrow ? 'Tomorrow' : Fmt.shortDay(s.date));
    final loading = saved.isLoading && !_back && _slips.isEmpty;
    final title = AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.5);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kStatusBarLight,
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: LayoutBuilder(
          builder: (context, page) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: AnimatedBuilder(
                animation: _end,
                builder: (context, child) => Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Color.lerp(AppColors.dark ? AppColors.raised : AppColors.primary, AppColors.primary, LineKit.seg(_end.value, 0.9, 1.7)),
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(32 * (1 - LineKit.seg(_end.value, 1.2, 1.9)))),
                  ),
                  child: child,
                ),
                child: LayoutBuilder(builder: (context, box) {
                  final top = MediaQuery.paddingOf(context).top + MediaQuery.textScalerOf(context).scale(62);
                  if (!_back) _stage = (box.biggest, top);
                  return Stack(fit: StackFit.expand, children: [
                    if (!loading)
                      Semantics(
                        label: front == null
                            ? null
                            : 'Saved token ${front.label}. ${front.patientName}, ${front.relation}. ${front.doctorName}, ${front.clinicName}. ${day(front)}, ${front.session}.',
                        child: CustomPaint(
                          painter: OfflinePainter(
                            clock: _clock,
                            pull: _pull,
                            swap: _swap,
                            end: _end,
                            trying: _trying,
                            front: front,
                            back: back,
                            session: (s) => '${day(s)}, ${s.session}',
                            stage: _stage!,
                            dark: AppColors.dark,
                          ),
                        ),
                      )
                    else
                      const Center(child: AsaniLoader(size: 56, color: AppColors.cream)),
                    Positioned(
                      left: Gap.xl,
                      right: Gap.xl,
                      top: MediaQuery.paddingOf(context).top + 14,
                      child: Semantics(
                        liveRegion: true,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_back ? "You're back online" : 'No internet', style: title),
                          Text(_back ? 'Opening Home' : (front == null || _updated == null ? '' : 'Last updated $_updated'),
                              style: AppText.bodyMedium.copyWith(fontSize: 14, color: AppColors.onPrimaryMuted)),
                        ]),
                      ),
                    ),
                  ]);
                }),
              ),
            ),
            // Folds away when the internet is back, so the green fills the screen.
            AnimatedBuilder(
              animation: _end,
              builder: (context, child) {
                final v = 1 - LineKit.io(LineKit.seg(_end.value, 1.2, 1.9));
                return v <= 0 ? const SizedBox.shrink() : ClipRect(child: Align(alignment: Alignment.topCenter, heightFactor: v, child: child));
              },
              child: IgnorePointer(ignoring: _back, child: _bottom(context, page.maxHeight, front, day)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bottom(BuildContext context, double height, SlipData? front, String Function(SlipData) day) {
    final small = height < 640;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(0, small ? 14 : 24, 0, small ? Gap.md : Gap.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_slips.length > 1)
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(46) + 32,
              child: LayoutBuilder(
                builder: (context, box) => ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                  children: [
                    for (final (i, s) in _slips.indexed)
                      Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 10),
                        child: SizedBox(width: (box.maxWidth - Gap.xl * 2 - 10) / (_slips.length > 2 ? 2.2 : 2), child: _PickCard(slip: s, day: day(s), on: s == front, onTap: () => _pick(s, front!))),
                      ),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(children: [
                Text(front == null ? 'No saved tokens' : 'Waiting for the internet',
                    textAlign: TextAlign.center, style: AppText.titleLarge.copyWith(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                const SizedBox(height: 6),
                Text(front == null ? 'Connect to the internet to see your tokens.' : 'Home opens by itself when it is back.',
                    textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(fontSize: 14.5, color: AppColors.textSecondary)),
              ]),
            ),
          SizedBox(height: small ? 14 : 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (front != null) ...[
                FilledButton(onPressed: () => context.push('/offline/slip/${front.tokenId}'), child: const Text('Show slip')),
                SizedBox(height: small ? 10 : 16),
              ],
              _again(front == null),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _again(bool filled) {
    final label = _trying ? const BusyLabel('Trying…') : Text(_still ? 'Still no internet' : 'Try again');
    return Semantics(
      liveRegion: _still,
      child: filled
          ? FilledButton(onPressed: _tryAgain, child: label)
          : OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), side: BorderSide(color: AppColors.accent, width: 1.5)),
              onPressed: _tryAgain,
              child: label,
            ),
    );
  }
}

class _PickCard extends StatelessWidget {
  const _PickCard({required this.slip, required this.day, required this.on, required this.onTap});
  final SlipData slip;
  final String day;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: 'Token ${slip.label}, ${slip.patientName}, $day',
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: on ? AppColors.raised : AppColors.raised.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: on ? AppColors.accent : AppColors.borderStrong, width: 2),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(slip.label, maxLines: 1, style: AppText.titleLarge.copyWith(fontSize: 22, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              Text('${slip.patientName.split(' ').first} · $day', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 13)),
            ]),
          ),
        ),
      );
}

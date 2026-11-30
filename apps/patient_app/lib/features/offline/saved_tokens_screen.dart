import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../token/slip_card.dart';
import 'offline_parts.dart';

/// Board P16: what a signed-in patient sees on opening the app without
/// internet (D-74). Only saved token slips: no queue numbers, no booking, no
/// cancelling, no bottom bar. The app goes to Home by itself once it can.
class SavedTokensScreen extends ConsumerStatefulWidget {
  const SavedTokensScreen({super.key});

  @override
  ConsumerState<SavedTokensScreen> createState() => _SavedTokensScreenState();
}

class _SavedTokensScreenState extends ConsumerState<SavedTokensScreen> {
  /// Long enough for the person to see that something was tried.
  static const _shortest = Duration(milliseconds: 700);
  bool _trying = false;

  Future<void> _tryAgain() async {
    if (_trying) return;
    setState(() => _trying = true);
    final auth = ref.read(authRepositoryProvider);
    try {
      await Future.wait([auth.retryAccount(), Future<void>.delayed(_shortest)]);
    } catch (e, st) {
      AppLogger.error('Try again failed', e, st);
    }
    if (!mounted) return;
    setState(() => _trying = false);
    if (auth.current.status == AuthStatus.offline) showSnack(context, 'Still no internet.');
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedTokensProvider);
    final today = dayKey(pktNow());
    final slips = saved.value?.from(today) ?? const <SlipData>[];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kStatusBarLight,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Header(subtitle: slips.isEmpty ? null : 'Your saved tokens'),
          Expanded(
            child: saved.isLoading
                ? const Center(child: AsaniLoader())
                : slips.isEmpty
                    ? const _Empty()
                    : ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, Gap.md), children: [
                        const SizedBox(height: Gap.lg),
                        Row(children: [
                          const Icon(Icons.schedule_rounded, size: 16, color: AppColors.textSecondary),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: Text('Last updated ${updatedLabel(saved.value!.updatedAt)}',
                                style: AppText.bodyMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
                          ),
                        ]),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(14)),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.warningText),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text('A token may have changed since then.',
                                  style: AppText.bodyMedium.copyWith(fontSize: 13, color: AppColors.warningText)),
                            ),
                          ]),
                        ),
                        for (final slip in slips) _SavedCard(slip: slip, today: today),
                      ]),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, Gap.md, 20, Gap.lg),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: _trying ? AppColors.primaryMid : null,
                ),
                onPressed: _tryAgain,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (_trying) const ButtonSpinner() else const Icon(Icons.refresh_rounded, size: 20),
                  const SizedBox(width: Gap.sm),
                  Text(_trying ? 'Trying…' : 'Try again'),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.subtitle});
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(Radii.header)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, Gap.md, 20, 22),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: AppColors.primaryMid, borderRadius: BorderRadius.circular(16)),
                child: const Icon(offlineIcon, color: AppColors.onPrimary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('No internet', style: AppText.titleLarge.copyWith(color: AppColors.onPrimary, fontSize: 24, fontWeight: FontWeight.w800)),
                  if (subtitle != null) Text(subtitle!, style: AppText.bodyMedium.copyWith(color: AppColors.onPrimaryMuted)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 34, vertical: Gap.lg),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 150,
              height: 150,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.cream, shape: BoxShape.circle),
              child: Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                child: const Icon(offlineIcon, size: 46, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: Gap.xl),
            Text('No saved tokens',
                textAlign: TextAlign.center, style: AppText.titleLarge.copyWith(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: Gap.sm),
            Text('Connect to the internet to see your tokens.',
                textAlign: TextAlign.center, style: AppText.bodyLarge.copyWith(fontSize: 15, color: AppColors.textSecondary)),
          ]),
        ),
      );
}

class _SavedCard extends StatelessWidget {
  const _SavedCard({required this.slip, required this.today});
  final SlipData slip;
  final String today;

  @override
  Widget build(BuildContext context) {
    final isToday = slip.date == today;
    final tomorrow = dayKey(parseDayKey(today).add(const Duration(days: 1)));
    final day = isToday ? 'Today' : (slip.date == tomorrow ? 'Tomorrow' : Fmt.shortDay(slip.date));
    void open() => context.push('/offline/slip/${slip.tokenId}');
    final muted = AppText.labelSmall.copyWith(fontSize: 12, color: AppColors.textSecondary);

    return Container(
      margin: const EdgeInsets.only(top: Gap.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.08), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 74,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('TOKEN', style: AppText.overline.copyWith(fontSize: 10, color: AppColors.textSecondary)),
                  FittedBox(
                    child: Text(slip.label,
                        style: AppText.displaySmall.copyWith(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.primary)),
                  ),
                ]),
              ),
              const SizedBox(width: Gap.sm),
              const DashedLine(axis: Axis.vertical),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                        color: isToday ? AppColors.primary : AppColors.cream, borderRadius: BorderRadius.circular(Radii.pill)),
                    child: Text(day,
                        style: AppText.labelSmall
                            .copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: isToday ? AppColors.onPrimary : AppColors.primary)),
                  ),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: slip.patientName),
                      TextSpan(
                          text: ' (${slip.relation})',
                          style: const TextStyle(fontWeight: FontWeight.w500, color: AppColors.textSecondary)),
                    ]),
                    style: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  Text('${slip.doctorName} · ${slip.clinicName}', style: muted),
                  Text(slip.session, style: muted),
                ]),
              ),
            ]),
          ),
        ),
        const Divider(height: 1, thickness: 1, color: AppColors.cream),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 10, 2),
          child: Row(children: [
            if (isToday) ...[
              const Icon(Icons.signal_cellular_alt_rounded, size: 15, color: AppColors.textSecondary),
              const SizedBox(width: 6),
            ],
            Expanded(child: isToday ? Text('Connect to see the live queue', style: muted) : const SizedBox.shrink()),
            const SizedBox(width: 6),
            // 40 dp high to look at, 48 dp to tap.
            Semantics(
              button: true,
              label: 'Show slip, token ${slip.label}',
              excludeSemantics: true,
              onTap: open,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: open,
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      widthFactor: 1,
                      child: Ink(
                        height: 40,
                        padding: const EdgeInsets.only(left: 12, right: 6),
                        decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('Show slip', style: AppText.labelMedium.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700)),
                          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.onPrimary),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

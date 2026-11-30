import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:asani_ui/asani_ui.dart';
import '../../data/providers.dart';
import '../../core/widgets/dead_end.dart';
import 'slip_actions.dart';
import 'slip_card.dart';

/// Full-screen token slip (board P5c, approved 2026-11-23): green header,
/// the slip card (clinic, status, tear line, big token, details, asani mark),
/// then Share slip / Save to gallery. A cancelled token is greyed with a red
/// CANCELLED stamp, a note and "Book a new token".
class TokenSlipScreen extends ConsumerStatefulWidget {
  const TokenSlipScreen({super.key, required this.tokenId});
  final String tokenId;

  @override
  ConsumerState<TokenSlipScreen> createState() => _TokenSlipScreenState();
}

class _TokenSlipScreenState extends ConsumerState<TokenSlipScreen> {
  @override
  Widget build(BuildContext context) {
    final tokenAsync = ref.watch(tokenProvider(widget.tokenId));
    final token = tokenAsync.value;
    final doctor = token == null ? null : ref.watch(doctorProvider(token.doctorId)).value;
    final clinic = token == null ? null : ref.watch(clinicProvider(token.clinicId)).value;
    if (token == null || doctor == null || clinic == null) {
      if (token == null && tokenAsync.hasError) {
        return LoadErrorScreen(error: tokenAsync.error, onRetry: () => ref.invalidate(tokenProvider(widget.tokenId)));
      }
      if (token == null && tokenAsync.hasValue) {
        return const NotFoundScreen(
            icon: Icons.confirmation_number_outlined, title: 'Token not found', message: 'This token is no longer available.');
      }
      return const LoadingScreen(message: 'Loading your slip…');
    }
    final cancelled = token.status == TokenStatus.cancelled;

    return StatusBarScrim(
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: SingleChildScrollView(
              child: Stack(children: [
                // Green header; the slip card overlaps its bottom edge.
                Container(
                  height: 190,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(Radii.header)),
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, Gap.sm, 20, 0),
                      child: Row(children: [
                        const HeaderBackButton(),
                        Expanded(
                          child: Text('Token slip',
                              textAlign: TextAlign.center,
                              style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 44),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    Text(cancelled ? 'This token can no longer be used' : 'Show this at reception when you arrive',
                        textAlign: TextAlign.center,
                        style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13)),
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: SlipCard.live(token, doctor, clinic),
                    ),
                    if (cancelled)
                      Container(
                        margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(color: AppColors.dangerContainer, borderRadius: BorderRadius.circular(14)),
                        child: Text(
                          [
                            'Cancelled${token.cancelledByClinic ? ' by clinic' : ''}'
                                '${token.cancelledAt == null ? '' : ' on ${DateFormat('EEE, d MMM, h:mm a').format(token.cancelledAt!)}'}',
                            ?token.cancelReason,
                          ].join(' · '),
                          style: AppText.bodyMedium.copyWith(color: AppColors.dangerText, fontSize: 13),
                        ),
                      ),
                    const SizedBox(height: Gap.lg),
                  ]),
                ),
              ]),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, Gap.lg),
              child: cancelled
                  ? FilledButton(
                      onPressed: () => context.push('/book/${token.clinicId}/${token.doctorId}?patient=${token.patientId}'),
                      child: const Text('Book a new token ›'),
                    )
                  : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      FilledButton.icon(
                        onPressed: () => shareSlip(context, ref, SlipCard.live(token, doctor, clinic)),
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('Share slip'),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 52,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(backgroundColor: AppColors.surface),
                          onPressed: () => saveSlip(context, ref, SlipCard.live(token, doctor, clinic)),
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Save to gallery'),
                        ),
                      ),
                    ]),
            ),
          ),
        ]),
      ),
    );
  }
}

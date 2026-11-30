import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/dead_end.dart';
import '../token/slip_actions.dart';
import '../token/slip_card.dart';
import 'offline_parts.dart';

/// Board P16 "Saved slip": the same slip card as the online one, without a
/// status label, with Share and Save to gallery.
class SavedSlipScreen extends ConsumerWidget {
  const SavedSlipScreen({super.key, required this.tokenId});
  final String tokenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedTokensProvider);
    if (saved.isLoading) return const LoadingScreen(message: 'Loading your slip…');
    final data = saved.value?.from(dayKey(pktNow())).where((s) => s.tokenId == tokenId).firstOrNull;
    if (data == null) {
      return const NotFoundScreen(
          icon: Icons.confirmation_number_outlined, title: 'Token not found', message: 'This token is not saved on this phone.');
    }
    final slip = SlipCard(data: data);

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
                        HeaderBackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/offline')),
                        Expanded(
                          child: Text('Token slip',
                              textAlign: TextAlign.center,
                              style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 44),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    Text('Show this at reception when you arrive',
                        textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13)),
                    const SizedBox(height: 22),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: slip),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, Gap.md, 20, Gap.lg),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(offlineIcon, size: 15, color: AppColors.textSecondary),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text('Offline · last updated ${updatedLabel(saved.value!.updatedAt)}',
                              textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(fontSize: 12, color: AppColors.textSecondary)),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, Gap.lg),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FilledButton.icon(
                  onPressed: () => shareSlip(context, ref, slip),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Share slip'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(backgroundColor: AppColors.surface),
                    onPressed: () => saveSlip(context, ref, slip),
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

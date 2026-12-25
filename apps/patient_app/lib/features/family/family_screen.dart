import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/error_state.dart';
import '../../data/providers.dart';
import 'family_line.dart';
import 'family_summary.dart';
import '../../data/keep_data.dart';

/// S-13 Family tab (PRD F-07, board P13, D-109): the Family pulse card, then everyone on one winding line. With only the
/// account owner the line shows three places to fill, and the button stays at the bottom.
class FamilyScreen extends ConsumerWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patients = ref.watch(myPatientsProvider);
    final tokensAsync = ref.watch(myTokensProvider);
    final tokens = tokensAsync.value ?? const <Token>[];
    // The account owner first, then the order they were added.
    final all = patients.value ?? const <Patient>[];
    final list = [...all.where((p) => p.isSelf), ...all.where((p) => !p.isSelf)];
    final ids = {for (final p in list) p.id};
    final visits = <String, int>{
      for (final p in list) p.id: tokens.where((t) => t.patientId == p.id && t.status == TokenStatus.completed).length,
    };
    final today = dayKey(pktNow());
    final liveTokens = (ref.watch(myActiveTokensProvider).value ?? const <Token>[]).where((t) => t.date == today && ids.contains(t.patientId)).toList();
    final due = ref.watch(upcomingFollowUpsProvider).where((f) => ids.contains(f.patientId)).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final alone = list.length == 1;
    // Waits for the tokens so it never shows numbers that are not loaded yet.
    final ready = list.isNotEmpty && tokensAsync.hasValue;

    MemberNote note(Patient p) {
      final token = liveTokens.where((t) => t.patientId == p.id).firstOrNull;
      if (token != null) return (text: 'Token ${token.label} today', dot: AppColors.accent);
      final f = due.where((f) => f.patientId == p.id).firstOrNull;
      if (f != null) return (text: 'Follow-up ${Fmt.shortDay(f.dueDate)}', dot: AppColors.lime);
      final n = visits[p.id] ?? 0;
      return (text: n == 0 ? 'No visits yet' : '$n ${n == 1 ? 'visit' : 'visits'}', dot: null);
    }

    return StatusBarScrim(
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: Column(children: [
          Expanded(
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Stack(children: [
                  // The card lies half on the header.
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, box) => Align(
                        alignment: Alignment.topCenter,
                        child: Container(
                          height: ready ? MediaQuery.paddingOf(context).top + _Top.height(context) + 34 : box.maxHeight,
                          decoration: AppColors.headerBox(36),
                        ),
                      ),
                    ),
                  ),
                  Column(children: [
                    _Top(count: patients.hasValue ? list.length : null),
                    if (ready)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Entrance(
                          child: FamilySummaryCard(
                            members: [for (final p in list) (name: p.name, visits: visits[p.id] ?? 0)],
                            liveTokens: liveTokens.length,
                            followUps: due.length,
                            onLiveTokens: () => context.go('/tokens'),
                            onFollowUps: due.isEmpty ? null : () => context.push('/family/${due.first.patientId}'),
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 18),
                  ]),
                ]),
              ),
              ...patients.show(
                loading: () => [SliverToBoxAdapter(child: LoadingArea(height: 240, onRetry: () => ref.invalidate(myPatientsProvider)))],
                error: (e) => [
                  SliverFillRemaining(hasScrollBody: false, child: ErrorState(error: e, onRetry: () => ref.invalidate(myPatientsProvider))),
                ],
                data: (_) => [
                  if (ready)
                    SliverPadding(
                      padding: EdgeInsets.only(bottom: alone ? Gap.lg : bottomClearance(context)),
                      sliver: SliverToBoxAdapter(child: FamilyLine(people: list, notes: {for (final p in list) p.id: note(p)})),
                    )
                  else if (list.isNotEmpty)
                    SliverToBoxAdapter(
                      child: tokensAsync.failed
                          ? ErrorState(error: tokensAsync.error, onRetry: () => ref.invalidate(myTokensProvider))
                          : LoadingArea(height: 240, onRetry: () => ref.invalidate(myTokensProvider)),
                    ),
                ],
              ),
            ]),
          ),
          if (alone && ready)
            Padding(
              padding: EdgeInsets.fromLTRB(24, Gap.sm, 24, bottomClearance(context, Gap.md)),
              child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => context.push('/family/new'), child: const Text('Add family member'))),
            ),
        ]),
      ),
    );
  }
}

/// "Family", how many people, and the round "+".
class _Top extends StatelessWidget {
  const _Top({required this.count});
  final int? count;

  static double height(BuildContext context) => 88 * MediaQuery.textScalerOf(context).scale(10).clamp(10, 15) / 10;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: SizedBox(
          height: height(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(header: true, child: Text('Family', style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 27, height: 1.2, fontWeight: FontWeight.w800))),
                  Text(
                    count == null ? '' : (count == 1 ? 'Only you so far' : '$count people'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13),
                  ),
                ]),
              ),
              Semantics(
                button: true,
                label: 'Add family member',
                excludeSemantics: true,
                onTap: () => context.push('/family/new'),
                child: Material(
                  color: AppColors.cream,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => context.push('/family/new'),
                    child: const SizedBox.square(dimension: 48, child: Icon(Icons.add_rounded, color: AppColors.primary, size: 28)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:asani_core/asani_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:asani_ui/asani_ui.dart';
import '../../data/providers.dart';
import 'active_tokens.dart';
import 'token_widgets.dart';
import 'tokens_empty.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../data/keep_data.dart';
import '../../core/errors/app_exception.dart';

/// S-12 Tokens tab: Active | Past (PRD F-08).
class TokensScreen extends ConsumerStatefulWidget {
  const TokensScreen({super.key});

  @override
  ConsumerState<TokensScreen> createState() => _TokensScreenState();
}

class _TokensScreenState extends ConsumerState<TokensScreen> {
  bool _past = false;

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(_past ? myPastTokensProvider : myActiveTokensProvider);
    final activeCount = ref.watch(myActiveTokensProvider).value?.length;
    final pastCount = ref.watch(myPastTokensProvider).value?.length;
    return StatusBarScrim(
      child: Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Board P6 S-12: green header, "My tokens", Active · n | Past.
          Container(
            decoration: AppColors.headerBox(Radii.header),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, Gap.xl, 20, 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('My tokens',
                      style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  _Segmented(past: _past, activeCount: activeCount, onChanged: (v) => setState(() => _past = v)),
                ]),
              ),
            ),
          ),
          Expanded(
            child: SlideSwitcher(
              // Both sides empty: the line changes its shape in place, the page does not slide.
              index: _past && !(activeCount == 0 && pastCount == 0) ? 1 : 0,
              child: tokens.show(
              loading: () => LoadingArea(onRetry: () => ref.invalidate(myTokensProvider)),
              error: (e) => ErrorState(error: e, onRetry: () => ref.invalidate(myTokensProvider)),
              data: (list) => list.isEmpty
                  // Board P14: the two empty screens.
                  ? TokensEmpty(past: _past)
                  : ListView(
                      padding: EdgeInsets.fromLTRB(Gap.screen, Gap.lg, Gap.screen, bottomClearance(context)),
                      children: Entrance.list([
                        // Active (board P14): the queue ring, then slim rows.
                        if (!_past) ActiveTokensView(tokens: list),
                        // Past: grouped by month (board), newest first.
                        for (var i = 0; _past && i < list.length; i++) ...[
                          if (i == 0 || _month(list[i].date) != _month(list[i - 1].date))
                            Padding(
                              padding: EdgeInsets.only(top: i == 0 ? 0 : Gap.sm, bottom: Gap.sm),
                              child: Text(_month(list[i].date),
                                  style: AppText.labelMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
                            ),
                          TokenListCard(token: list[i]),
                        ],
                        // Past list: the live query holds the latest 100; older ones on demand.
                        if (_past) const _LoadOlder(),
                      ]),
                    ),
            )),
          ),
        ],
      ),
    ));
  }
}

String _month(String dayKey) => DateFormat('MMMM y').format(parseDayKey(dayKey));

class _LoadOlder extends ConsumerWidget {
  const _LoadOlder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(olderTokensProvider);
    if (s.done) return const Center(child: Text('No older tokens.'));
    return Center(
      child: TextButton(
        onPressed: s.loading
            ? null
            : () async {
                final e = await ref.read(olderTokensProvider.notifier).loadMore();
                if (e != null && context.mounted) {
                  showSnack(context, e is AppException ? e.message : 'Could not load older tokens. Please try again.');
                }
              },
        child: s.loading ? const BusyLabel('Loading…') : const Text('Load older tokens'),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.past, required this.activeCount, required this.onChanged});
  final bool past;
  final int? activeCount;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool value) {
      final selected = past == value;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: GestureDetector(
            onTap: () => onChanged(value),
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              child: Text(label,
                  style: AppText.labelMedium.copyWith(
                      color: selected ? AppColors.accent : AppColors.onPrimaryMuted,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600)),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.headerChip, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Stack(children: [
        // The pill slides to the chosen side.
        Positioned.fill(
          child: AnimatedAlign(
            alignment: past ? Alignment.centerRight : Alignment.centerLeft,
            duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 320),
            curve: Motion.out,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: AppColors.raised, borderRadius: BorderRadius.circular(Radii.pill), boxShadow: AppColors.tileShadow),
              ),
            ),
          ),
        ),
        Row(children: [seg(activeCount == null || activeCount == 0 ? 'Active' : 'Active · $activeCount', false), seg('Past', true)]),
      ]),
    );
  }
}

import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:asani_ui/asani_ui.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/person_photo.dart';
import '../../data/providers.dart';
import 'family_summary.dart';
import 'profile_form.dart';

/// S-13 Family tab (PRD F-07, boards P6, P13 and P17): a dark "family album" header with a polaroid for
/// each person (their photo, or an empty one), the family summary card, and one row per person
/// (photo, name, relation · age · sex, and visits or "Follow-up").
class FamilyScreen extends ConsumerStatefulWidget {
  const FamilyScreen({super.key});

  @override
  ConsumerState<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends ConsumerState<FamilyScreen> {
  /// Which person is at the front of the album (P17b); the list below lights up the same person.
  int _front = 0;

  @override
  Widget build(BuildContext context) {
    final patients = ref.watch(myPatientsProvider);
    final tokensAsync = ref.watch(myTokensProvider);
    final tokens = tokensAsync.value ?? const <Token>[];
    final followUps = ref.watch(upcomingFollowUpsProvider);
    final count = patients.value?.length;

    final list = patients.value ?? const <Patient>[];
    final front = list.isEmpty ? 0 : _front.clamp(0, list.length - 1);
    final ids = {for (final p in list) p.id};
    final visits = <String, int>{
      for (final p in list) p.id: tokens.where((t) => t.patientId == p.id && t.status == TokenStatus.completed).length,
    };
    final today = dayKey(pktNow());
    final liveTokens = (ref.watch(myActiveTokensProvider).value ?? const <Token>[])
        .where((t) => t.date == today && ids.contains(t.patientId))
        .length;
    final due = followUps.where((f) => ids.contains(f.patientId)).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    // Always there once there are profiles, also with nothing to count (D-69). Waits for the tokens so it never
    // shows numbers that are not loaded yet.
    final showSummary = list.isNotEmpty && tokensAsync.hasValue;

    return StatusBarScrim(
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _AlbumHeader(people: list, count: count, front: front, onFront: (i) => setState(() => _front = i))),
            if (showSummary)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: FamilySummaryCard(
                    members: [for (final p in list) (name: p.name, visits: visits[p.id] ?? 0)],
                    liveTokens: liveTokens,
                    followUps: due.length,
                    onLiveTokens: () => context.go('/tokens'),
                    onFollowUps: due.isEmpty ? null : () => context.push('/family/${due.first.patientId}'),
                  ),
                ),
              ),
            ...patients.when(
              loading: () => const [SliverPadding(padding: EdgeInsets.all(Gap.screen), sliver: SliverToBoxAdapter(child: SkeletonList()))],
              error: (e, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(myPatientsProvider)),
                ),
              ],
              data: (list) => [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, 16, 18, bottomClearance(context)),
                  sliver: SliverList.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return _MemberRow(patient: p, visits: visits[p.id] ?? 0, followUpDue: followUps.any((f) => f.patientId == p.id), highlight: list.length > 1 && i == front);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The dark header: "Family", how many people, a glass "+", and the polaroids.
class _AlbumHeader extends StatelessWidget {
  const _AlbumHeader({required this.people, required this.count, required this.front, required this.onFront});
  final List<Patient> people;
  final int? count;
  final int front;
  final ValueChanged<int> onFront;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment(-0.3, -1), end: Alignment(0.3, 1), colors: [Color(0xFF00221F), AppColors.navy, AppColors.primaryMid], stops: [0, 0.55, 1]),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, Gap.xl, 20, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Family', style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    count == null ? 'Book tokens for anyone in your family.' : 'Your family album · $count ${count == 1 ? 'person' : 'people'}',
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
                  color: AppColors.cream.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.cream.withValues(alpha: 0.22))),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => context.push('/family/new'),
                    child: const SizedBox.square(dimension: 48, child: Icon(Icons.add_rounded, color: AppColors.onPrimary, size: 26)),
                  ),
                ),
              ),
            ]),
          ),
          if (people.isNotEmpty)
            _Deck(people: people, front: front, onFront: onFront)
          else
            const SizedBox(height: 28),
        ]),
      ),
    );
  }
}

/// P17b: the polaroids lie in a stack; swipe the front one sideways and the next person rises. Tap opens a person.
class _Deck extends StatefulWidget {
  const _Deck({required this.people, required this.front, required this.onFront});
  final List<Patient> people;
  final int front;
  final ValueChanged<int> onFront;

  @override
  State<_Deck> createState() => _DeckState();
}

class _DeckState extends State<_Deck> {
  double _drag = 0;
  bool _dragging = false;

  /// dx, dy, tilt (degrees), scale for the card at each depth, on the board's 390 px wide screen.
  static const _poses = [(0.0, 0.0, -2.0, 1.0), (60.0, 14.0, 6.0, 0.88), (-80.0, 28.0, -10.0, 0.8), (78.0, 30.0, 11.0, 0.74)];

  void _go(int step) {
    final n = widget.people.length;
    if (n < 2) return;
    widget.onFront((widget.front + step) % n < 0 ? (widget.front + step) % n + n : (widget.front + step) % n);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.people.length;
    final reduce = MediaQuery.of(context).disableAnimations;
    final duration = _dragging || reduce ? Duration.zero : const Duration(milliseconds: 380);
    final who = widget.people[widget.front];
    return LayoutBuilder(builder: (context, box) {
      final k = box.maxWidth / 390;
      // Back to front, so the front card is painted last.
      final order = [for (var d = (n < 4 ? n : 4) - 1; d >= 0; d--) d];
      return Column(mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: n < 2 ? null : (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: n < 2 ? null : (d) => setState(() => _drag += d.delta.dx),
          onHorizontalDragEnd: n < 2
              ? null
              : (d) {
                  final v = d.primaryVelocity ?? 0;
                  final step = (_drag < -60 || v < -300) ? 1 : ((_drag > 60 || v > 300) ? -1 : 0);
                  setState(() {
                    _dragging = false;
                    _drag = 0;
                  });
                  if (step != 0) _go(step);
                },
          child: SizedBox(
            height: 250,
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              for (final depth in order)
                Positioned(
                  left: 110 * k,
                  top: 14,
                  child: AnimatedContainer(
                    key: ValueKey(widget.people[(widget.front + depth) % n].id),
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    transformAlignment: const Alignment(0, 0.8),
                    transform: Matrix4.identity()
                      ..translateByDouble((_poses[depth].$1 * k) + (depth == 0 ? _drag : 0), _poses[depth].$2, 0, 1)
                      ..rotateZ((_poses[depth].$3 + (depth == 0 ? _drag / 20 : 0)) * math.pi / 180)
                      ..scaleByDouble(_poses[depth].$4, _poses[depth].$4, 1, 1),
                    child: ExcludeSemantics(
                      excluding: depth != 0, // behind cards are decoration; the list below names everyone
                      child: IgnorePointer(
                        ignoring: depth != 0,
                        child: _Polaroid(
                        patient: widget.people[(widget.front + depth) % n],
                        photo: 150,
                        angle: 0,
                        label: widget.people[(widget.front + depth) % n].isSelf ? '${widget.people[(widget.front + depth) % n].name.split(' ').first} · You' : widget.people[(widget.front + depth) % n].name.split(' ').first,
                          big: true,
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 2),
        Semantics(
          liveRegion: true,
          child: Text('${who.name}${n > 1 ? ' · ${widget.front + 1} of $n' : ''}', style: AppText.labelSmall.copyWith(color: const Color(0xFFC6D8D2), fontSize: 13, fontWeight: FontWeight.w600)),
        ),
        if (n > 1) ...[
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < n; i++)
              AnimatedContainer(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == widget.front ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(color: i == widget.front ? AppColors.cream : AppColors.cream.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(999)),
              ),
          ]),
        ],
        const SizedBox(height: 18),
      ]);
    });
  }
}

/// One polaroid: the photo (or an empty striped one), and the first name underneath. Tap opens the person.
class _Polaroid extends ConsumerWidget {
  const _Polaroid({required this.patient, required this.photo, required this.angle, required this.label, this.big = false});
  final Patient patient;
  final double photo;
  final double angle;
  final String label;
  final bool big;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(photoProvider(patient.id)).value;
    final pad = big ? 10.0 : 9.0;
    return Semantics(
      button: true,
      label: '${patient.name}${patient.isSelf ? ', you' : ''}',
      excludeSemantics: true,
      onTap: () => context.push('/family/${patient.id}'),
      child: Transform.rotate(
        angle: angle * math.pi / 180,
        child: GestureDetector(
          onTap: () => context.push('/family/${patient.id}'),
          child: Container(
            padding: EdgeInsets.fromLTRB(pad, pad, pad, big ? 38 : 34),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 36, offset: Offset(0, 18))],
            ),
            child: Stack(clipBehavior: Clip.none, children: [
              SizedBox.square(
                dimension: photo,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: bytes != null ? Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true) : _Empty(size: photo, name: patient.name),
                ),
              ),
              Positioned(
                left: -pad,
                right: -pad,
                bottom: big ? -31 : -28,
                child: Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppText.labelMedium.copyWith(fontWeight: FontWeight.w700, fontSize: big ? 14 : 13, color: AppColors.textPrimary)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// An empty polaroid: soft stripes and a forest circle with the person's initials.
class _Empty extends StatelessWidget {
  const _Empty({required this.size, required this.name});
  final double size;
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment(-0.8, -0.8),
            tileMode: TileMode.repeated,
            colors: [AppColors.cream, AppColors.cream, Color(0xFFE9E4D7), Color(0xFFE9E4D7)],
            stops: [0, 0.5, 0.5, 1],
          ),
        ),
        alignment: Alignment.center,
        child: Container(
          width: size * 0.4,
          height: size * 0.4,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
          child: Text(Fmt.initials(name), style: AppText.labelMedium.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700, fontSize: size * 0.13)),
        ),
      );
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.patient, required this.visits, required this.followUpDue, this.highlight = false});
  final bool highlight;
  final Patient patient;
  final int visits;
  final bool followUpDue;

  @override
  Widget build(BuildContext context) {
    final sub = patientSubtitle(patient, shortGender: true);
    return Semantics(
      button: true,
      label: '${patient.name}, ${patientSubtitle(patient)}. ${followUpDue ? 'Follow-up due' : '$visits visits'}',
      excludeSemantics: true,
      onTap: () => context.push('/family/${patient.id}'),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: highlight ? AppColors.primary : const Color(0xFFEDE8DC), width: highlight ? 1.5 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/family/${patient.id}'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(children: [
                PersonPhoto(patientId: patient.id, name: patient.name, size: 48, circle: false, cornerRadius: 14, dark: patient.isSelf),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(patient.name, style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(sub, style: AppText.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: followUpDue ? AppColors.primary : AppColors.cream, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text(
                    followUpDue ? 'Follow-up' : (visits == 0 ? 'No visits yet' : '$visits ${visits == 1 ? 'visit' : 'visits'}'),
                    style: AppText.labelSmall.copyWith(fontSize: 11, fontWeight: FontWeight.w600, color: followUpDue ? AppColors.onPrimary : AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: Color(0xFFC9C2B0)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

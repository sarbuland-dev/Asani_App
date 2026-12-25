import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/line_header.dart';
import '../../core/widgets/line_rows.dart';
import '../../core/widgets/ring_flight.dart';
import '../../data/providers.dart';
import '../home/home_screen.dart' show followUpBookingPath;
import '../photos/portrait.dart';
import 'person_fields.dart';
import '../../core/router/button_loader.dart';
import '../../data/keep_data.dart';
import '../../core/widgets/error_state.dart';

/// S-15 member page (PRD F-08, F-09; board P17b, D-109): the person's ring with visits and clinics beside it, then the line
/// down the left side with a coming follow-up on top and every token, newest first. Before the first visit it shows the
/// three steps of one instead. The button books for this person.
class ProfileDetailScreen extends ConsumerStatefulWidget {
  const ProfileDetailScreen({super.key, required this.patientId, this.from});
  final String patientId;

  /// Where the ring stood on the Family tab.
  final RingSpot? from;

  @override
  ConsumerState<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends ConsumerState<ProfileDetailScreen> with RingAway {
  final _ring = GlobalKey();

  /// Kept: the router forgets it when it builds the page again.
  late final _from = widget.from;

  void _photo() {
    if (away == null) flyTo('/family/${widget.patientId}/photo', who: widget.patientId, from: RingSpot.of(_ring, 11));
  }

  Future<void> _book() async {
    // Search finds the doctor; the booking page then starts with this person.
    final pick = ref.read(bookingForProvider.notifier);
    final router = GoRouter.of(context);
    pick.set(widget.patientId);
    void clear() {
      final at = router.state.matchedLocation;
      if (const ['/home', '/tokens', '/account'].contains(at) || at.startsWith('/family')) {
        router.routerDelegate.removeListener(clear);
        pick.set(null);
      }
    }

    router.push('/search');
    router.routerDelegate.addListener(clear);
  }

  @override
  Widget build(BuildContext context) {
    final patients = ref.watch(myPatientsProvider);
    final patient = patients.value?.where((p) => p.id == widget.patientId).firstOrNull;
    if (patient == null) {
      return Scaffold(
        appBar: AppBar(),
        body: patients.isLoading && !patients.hasError
            ? LoadingArea(onRetry: () => ref.invalidate(myPatientsProvider))
            : patients.failed
                ? ErrorState(error: patients.error, onRetry: () => ref.invalidate(myPatientsProvider))
                : const EmptyState(icon: Icons.person_off_outlined, title: 'Profile not found', message: 'This profile was removed.'),
      );
    }
    final tokensAsync = ref.watch(myTokensProvider);
    final tokens = (tokensAsync.value ?? const <Token>[]).where((t) => t.patientId == patient.id).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final followUps = ref.watch(upcomingFollowUpsProvider).where((f) => f.patientId == patient.id).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    // A token still in play comes first; the ones that were not visited have their own heading (D-68).
    final live = ref.watch(tokenIsLiveProvider);
    final active = tokens.where(live).toList();
    final completed = tokens.where((t) => t.status == TokenStatus.completed && !live(t)).toList();
    final notVisited = tokens.where((t) => t.status != TokenStatus.completed && !live(t)).toList();
    final visits = completed.length, clinics = completed.map((t) => t.clinicId).toSet().length, age = patient.age();
    final fresh = tokens.isEmpty && followUps.isEmpty;
    final photo = ref.watch(photoProvider(patient.id)).value;
    final face = FaceDisc(photo: photo, initials: Fmt.initials(patient.name));
    final first = patient.name.split(' ').first;
    final reduced = Motion.reduced(context);

    return RingFlight(
      from: _from,
      target: _ring,
      width: 11,
      face: face,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: kStatusBarLight,
        child: Scaffold(
          backgroundColor: AppColors.page,
          body: Column(children: [
            LineHeader(title: patient.name, subtitle: personLine(patient), action: 'Edit', onAction: () => context.push('/family/${patient.id}/edit')),
            Expanded(
              child: !tokensAsync.hasValue
                  ? tokensAsync.failed
                      ? ErrorState(error: tokensAsync.error, onRetry: () => ref.invalidate(myTokensProvider))
                      : LoadingArea(onRetry: () => ref.invalidate(myTokensProvider))
                  : ClipRect(child: LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            SizedBox(
                              height: 192,
                              child: Stack(alignment: Alignment.topCenter, children: [
                                Positioned(top: -8, child: Container(width: 15, height: 50, color: AppColors.accent)),
                                Positioned(
                                  top: 28.5,
                                  child: Visibility.maintain(
                                    visible: away == null,
                                    child: ExcludeSemantics(
                                      child: GestureDetector(
                                        onTap: _photo,
                                        child: RingLanding(from: _from, child: SizedBox.square(key: _ring, dimension: 143, child: RingFace(width: 11, face: face))),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 124,
                                  left: box.maxWidth / 2 + 24,
                                  child: _Camera(label: photo == null ? 'Add photo' : 'Change photo', onTap: _photo),
                                ),
                                Positioned(left: 8, width: box.maxWidth / 2 - 82, top: 72, child: _Stat('$visits', visits == 1 ? 'visit' : 'visits')),
                                Positioned(
                                  right: 8,
                                  width: box.maxWidth / 2 - 82,
                                  top: 72,
                                  child: visits == 0 && age != null
                                      ? _Stat('$age', age == 1 ? 'year old' : 'years old')
                                      : _Stat('$clinics', clinics == 1 ? 'clinic' : 'clinics'),
                                ),
                              ]),
                            ),
                            ConstrainedBox(constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 192)), child: LineRows(
                              fromRing: true,
                              wait: reduced || _from == null ? 0.2 : 0.65,
                              gap: fresh ? 28 : 14,
                              reached: fresh ? 0 : 9999,
                              rows: fresh
                                  ? const [
                                      LineRow(_Step('Book a token', 'Pick a doctor and a day'), node: LineNode.step1),
                                      LineRow(_Step('Wait at home', 'We tell you when the turn is near'), node: LineNode.step2),
                                      LineRow(_Step('See the doctor', 'The visit is then saved here'), node: LineNode.step3),
                                    ]
                                  : [
                                      for (final f in followUps) LineRow(_FollowUpRow(f), node: LineNode.clock),
                                      for (final t in active) LineRow(_VisitRow(t, active: true), node: LineNode.open),
                                      for (final t in completed) LineRow(_VisitRow(t), node: LineNode.open),
                                      if (notVisited.isNotEmpty) ...[
                                        LineRow(Semantics(
                                          header: true,
                                          child: Text('Not visited', style: AppText.labelMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
                                        )),
                                        for (final t in notVisited) LineRow(_VisitRow(t), node: LineNode.open),
                                      ],
                                    ],
                            )),
                          ]),
                        ),
                      ),
                    )),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, Gap.sm, 24, bottomClearance(context, Gap.xl)),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: _book, child: Text('Book a token for $first', maxLines: 1, overflow: TextOverflow.ellipsis)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Camera extends StatelessWidget {
  const _Camera({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.dark ? AppColors.background : AppColors.surface, width: 3),
                ),
                child: Icon(Icons.photo_camera_outlined, size: 18, color: AppColors.onFill),
              ),
            ),
          ),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Column(children: [
          Text(value, style: AppText.headline.copyWith(fontSize: 24, height: 1.2, fontWeight: FontWeight.w800)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.textSecondary))),
        ]),
      );
}

/// A cream row beside the line.
class _Row extends StatelessWidget {
  const _Row({required this.title, required this.sub, this.end, this.onTap, this.height = 58});
  final String title, sub;
  final Widget? end;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.raised,
        borderRadius: BorderRadius.circular(17),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
              child: Row(children: [
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelLarge.copyWith(fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w700)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 12.5, height: 1.35, color: AppColors.textSecondary)),
                  ]),
                ),
                if (end != null) ...[const SizedBox(width: 8), end!],
              ]),
            ),
          ),
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.title, this.sub);
  final String title, sub;

  @override
  Widget build(BuildContext context) => _Row(title: title, sub: sub, height: 76);
}

/// Empty until the doctor is loaded.
String _doctor(Doctor? d) => d?.name ?? '';

class _FollowUpRow extends ConsumerWidget {
  const _FollowUpRow(this.followUp);
  final FollowUp followUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doctor = _doctor(ref.watch(doctorProvider(followUp.doctorId)).value);
    final days = DateTime.parse(followUp.dueDate).difference(DateTime.parse(dayKey(pktNow()))).inDays;
    final when = days <= 0 ? 'today' : (days == 1 ? 'tomorrow' : 'in $days days');
    void book() => context.push(followUpBookingPath(followUp));
    return _Row(
      title: 'Follow-up, ${Fmt.shortDay(followUp.dueDate)}',
      sub: [if (doctor.isNotEmpty) doctor, when].join(' · '),
      end: Semantics(
        button: true,
        label: 'Book this follow-up',
        excludeSemantics: true,
        onTap: book,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: book,
          child: SizedBox(
            height: 48,
            child: Center(
              widthFactor: 1,
              child: LoaderSpot(color: AppColors.fill, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
                decoration: BoxDecoration(color: AppColors.fill, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Text('Book', style: AppText.labelMedium.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.onFill)),
              )),
            ),
          ),
        ),
      ),
    );
  }
}

/// One token: the day, doctor · clinic, and its number. Opens the finished visit (or the live token).
class _VisitRow extends ConsumerWidget {
  const _VisitRow(this.token, {this.active = false});
  final Token token;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = token.status == TokenStatus.completed;
    final state = active
        ? 'Active'
        : switch (token.status) {
            TokenStatus.completed => null,
            TokenStatus.cancelled => 'Cancelled',
            TokenStatus.noShow => 'Missed',
            _ => token.status.label,
          };
    return _Row(
      title: [Fmt.shortDay(token.date), ?state].join(' · '),
      sub: [_doctor(ref.watch(doctorProvider(token.doctorId)).value), ref.watch(clinicProvider(token.clinicId)).value?.name ?? ''].where((s) => s.isNotEmpty).join(' · '),
      onTap: () => context.push('/token/${token.id}'),
      end: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(token.label, style: AppText.titleMedium.copyWith(fontSize: 17, fontWeight: FontWeight.w800, color: active || done ? AppColors.accent : AppColors.textSecondary)),
      ),
    );
  }
}

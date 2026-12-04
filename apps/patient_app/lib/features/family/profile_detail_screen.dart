import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:asani_ui/asani_ui.dart';
import '../../data/providers.dart';
import '../home/home_screen.dart' show followUpBookingPath;
import '../photos/photo_flow.dart';
import '../../core/widgets/bottom_clearance.dart';

/// S-15 profile detail (PRD F-08, F-09; board P6): green header with back,
/// "Profile" and Edit, the person, and Visits · n | Follow-ups · n tabs.
/// Visits: the next follow-up (lime) then every token, newest first.
class ProfileDetailScreen extends ConsumerStatefulWidget {
  const ProfileDetailScreen({super.key, required this.patientId});
  final String patientId;

  @override
  ConsumerState<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends ConsumerState<ProfileDetailScreen> {
  bool _followUps = false;

  @override
  Widget build(BuildContext context) {
    final patients = ref.watch(myPatientsProvider);
    final patient = patients.value?.where((p) => p.id == widget.patientId).firstOrNull;
    if (patient == null) {
      return StatusBarScrim(
        child: Scaffold(
          appBar: AppBar(),
          body: patients.isLoading
              ? const Center(child: AsaniLoader())
              : const EmptyState(icon: Icons.person_off_outlined, title: 'Profile not found', message: 'This profile was removed.'),
        ),
      );
    }
    final tokens = (ref.watch(myTokensProvider).value ?? const <Token>[]).where((t) => t.patientId == widget.patientId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final followUps = ref.watch(upcomingFollowUpsProvider).where((f) => f.patientId == widget.patientId).toList();
    // The Visits list is exactly what the tab counts: completed visits. A token
    // still in play and the ones that were not visited have their own headings (D-68).
    final live = ref.watch(tokenIsLiveProvider);
    final active = tokens.where(live).toList();
    final completed = tokens.where((t) => t.status == TokenStatus.completed && !live(t)).toList();
    final notVisited = tokens.where((t) => t.status != TokenStatus.completed && !live(t)).toList();
    final visits = completed.length;

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: Gap.sm, bottom: Gap.sm),
          child: Semantics(
            header: true,
            child: Text(text, style: AppText.labelMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
          ),
        );

    Widget tab(String label, bool on, VoidCallback onTap) => Expanded(
          child: Semantics(
            button: true,
            selected: on,
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: on ? AppColors.primary : AppColors.border, width: on ? 3 : 1)),
                ),
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: AppText.labelMedium.copyWith(color: on ? AppColors.primary : AppColors.textSecondary, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        );

    // Board P17 (step 4): a full photo header, glass cards on the dark green, then the visits on a light sheet.
    final clinics = completed.map((t) => t.clinicId).toSet().length;
    final lastVisit = completed.isEmpty ? null : (completed.map((t) => t.date).toList()..sort()).last;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final subtitle = [if (patient.age() != null) '${patient.age()}', patient.gender.label, '$visits ${visits == 1 ? 'visit' : 'visits'}'].join(' · ');

    return StatusBarScrim(
      child: Scaffold(
        backgroundColor: AppColors.navy,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            _MemberHero(patient: patient, subtitle: subtitle),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (followUps.isNotEmpty) ...[_DueCard(followUp: followUps.first), const SizedBox(height: 12)],
                Row(children: [
                  Expanded(child: _GlassStat(value: '$visits', label: 'Visits')),
                  const SizedBox(width: 10),
                  Expanded(child: _GlassStat(value: '$clinics', label: 'Clinics')),
                  const SizedBox(width: 10),
                  Expanded(child: _GlassStat(value: lastVisit == null ? '—' : months[(int.tryParse(lastVisit.substring(5, 7)) ?? 1) - 1], label: 'Last visit')),
                ]),
              ]),
            ),
            const SizedBox(height: 18),
            Container(
              constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * 0.4),
              decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(children: [
                    tab('Visits · $visits', !_followUps, () => setState(() => _followUps = false)),
                    tab('Follow-ups · ${followUps.length}', _followUps, () => setState(() => _followUps = true)),
                  ]),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, bottomClearance(context)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_followUps) ...[
                  if (followUps.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Gap.xl),
                      child: Text('No follow-ups due.', textAlign: TextAlign.center, style: AppText.bodyMedium),
                    ),
                  for (final f in followUps) _FollowUpCard(followUp: f),
                ] else ...[
                  if (followUps.isNotEmpty) _FollowUpCard(followUp: followUps.first),
                  if (active.isNotEmpty) ...[
                    heading(active.length == 1 ? 'Active token' : 'Active tokens'),
                    for (final t in active) _VisitCard(token: t),
                    if (completed.isNotEmpty) heading('Visits'),
                  ],
                  if (completed.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Gap.xl),
                      child: Text('No visits yet.', textAlign: TextAlign.center, style: AppText.bodyMedium),
                    ),
                  for (final t in completed) _VisitCard(token: t),
                  if (notVisited.isNotEmpty) ...[
                    heading('Not visited'),
                    for (final t in notVisited) _VisitCard(token: t),
                  ],
                  const SizedBox(height: Gap.md),
                  FilledButton(
                    onPressed: () => context.go('/home'),
                    child: const Text('Book a token'),
                  ),
                ],
              ]),
            ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Photo header of a person (board P17): the photo fills it (or soft initials until one is added),
/// with back and edit on top, and the name, Change photo and Edit details at the bottom.
class _MemberHero extends ConsumerWidget {
  const _MemberHero({required this.patient, required this.subtitle});
  final Patient patient;
  final String subtitle;

  Widget _glass({required Widget child, required VoidCallback onTap, required String label, double radius = 999}) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: AppColors.cream.withValues(alpha: 0.14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: AppColors.cream.withValues(alpha: 0.22))),
          child: InkWell(borderRadius: BorderRadius.circular(radius), onTap: onTap, child: child),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(photoProvider(patient.id)).value;
    final height = (MediaQuery.sizeOf(context).height * 0.55).clamp(360.0, 470.0);
    return SizedBox(
      height: height,
      child: Stack(fit: StackFit.expand, children: [
        if (bytes != null)
          ExcludeSemantics(child: Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true))
        else
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment(-0.3, -1), end: Alignment(0.3, 1), colors: [Color(0xFF00221F), AppColors.navy, AppColors.primaryMid], stops: [0, 0.55, 1]),
            ),
            child: Align(
              alignment: const Alignment(0, -0.35),
              child: Container(
                width: 132,
                height: 132,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.cream, shape: BoxShape.circle),
                child: Text(Fmt.initials(patient.name), style: AppText.headline.copyWith(color: AppColors.primary, fontSize: 46, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x5900221F), Color(0x0000221F), Color(0x2600221F), AppColors.navy],
              stops: [0, 0.3, 0.55, 1],
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const HeaderBackButton(),
                _glass(
                  label: 'Edit details',
                  onTap: () => context.push('/family/${patient.id}/edit'),
                  child: const SizedBox.square(dimension: 48, child: Icon(Icons.edit_outlined, color: AppColors.onPrimary, size: 22)),
                ),
              ]),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: AppColors.cream.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.cream.withValues(alpha: 0.22))),
                child: Text(patient.isSelf ? 'You' : patient.relation.label, style: AppText.labelSmall.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 8),
              Text(patient.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
              Text(subtitle, style: AppText.bodyMedium.copyWith(color: AppColors.onPrimaryMuted)),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.cream, foregroundColor: AppColors.primary, minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: () => changePhoto(context, ref, patient),
                  icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  label: Text(bytes == null ? 'Add photo' : 'Change photo'),
                ),
                _glass(
                  label: 'Edit details',
                  radius: 16,
                  onTap: () => context.push('/family/${patient.id}/edit'),
                  child: SizedBox(
                    height: 48,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Center(
                        widthFactor: 1,
                        child: Text('Edit details', style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// A glass number card: Visits, Clinics, Last visit.
class _GlassStat extends StatelessWidget {
  const _GlassStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label: $value',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: AppColors.cream.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.cream.withValues(alpha: 0.22))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
            Text(label, style: AppText.labelSmall.copyWith(color: AppColors.primarySoft, fontSize: 12)),
          ]),
        ),
      );
}

/// "Follow-up due Tue, 24 Nov" on a glass card; tap books it.
class _DueCard extends ConsumerWidget {
  const _DueCard({required this.followUp});
  final FollowUp followUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doctor = ref.watch(doctorProvider(followUp.doctorId)).value;
    final clinic = ref.watch(clinicProvider(followUp.clinicId)).value;
    final doc = (doctor?.name ?? '').split(' ').take(2).join(' ');
    return Semantics(
      button: true,
      label: 'Follow-up due ${Fmt.shortDay(followUp.dueDate)}. Book it.',
      excludeSemantics: true,
      onTap: () => context.push(followUpBookingPath(followUp)),
      child: Material(
        color: AppColors.cream.withValues(alpha: 0.14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AppColors.cream.withValues(alpha: 0.22))),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push(followUpBookingPath(followUp)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.event_repeat_rounded, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Follow-up due ${Fmt.shortDay(followUp.dueDate)}', style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
                  Text([doc, clinic?.name ?? ''].where((e) => e.isNotEmpty).join(' · '), style: AppText.labelSmall.copyWith(color: AppColors.primarySoft, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.primarySoft),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Lime follow-up card with Book (board P6).
class _FollowUpCard extends ConsumerWidget {
  const _FollowUpCard({required this.followUp});
  final FollowUp followUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doctor = ref.watch(doctorProvider(followUp.doctorId)).value;
    final doc = (doctor?.name ?? '').split(' ').take(2).join(' ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(gradient: AppColors.limeGradient, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('FOLLOW-UP DUE',
                  style: AppText.labelSmall.copyWith(color: AppColors.onLimeMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
              Text('${Fmt.shortDay(followUp.dueDate)} · $doc',
                  style: AppText.labelMedium.copyWith(color: AppColors.onLime, fontWeight: FontWeight.w700)),
            ]),
          ),
          Material(
            color: AppColors.onLime,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => context.push(followUpBookingPath(followUp)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Text('Book', style: AppText.labelMedium.copyWith(color: AppColors.cream, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// One visit: token tile, date, doctor · clinic · wait, and a status chip.
class _VisitCard extends ConsumerWidget {
  const _VisitCard({required this.token});
  final Token token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doctor = ref.watch(doctorProvider(token.doctorId)).value;
    final clinic = ref.watch(clinicProvider(token.clinicId)).value;
    final status = token.status;
    final completed = status == TokenStatus.completed;
    final (chip, bg, fg) = switch (status) {
      TokenStatus.completed => ('Done', AppColors.successContainer, AppColors.successText),
      TokenStatus.cancelled => ('Cancelled', AppColors.dangerContainer, AppColors.dangerText),
      TokenStatus.noShow => ('Missed', AppColors.warningContainer, AppColors.warningText),
      _ when status.isOpenForPatient => ('Active', AppColors.primaryContainer, AppColors.primary),
      _ => (status.label, AppColors.cream, AppColors.textSecondary),
    };
    final doc = (doctor?.name ?? '').split(' ').take(2).join(' ');
    final sub = [
      doc,
      clinic?.name ?? '',
      if (completed && token.waitedMinutes != null) 'waited ${token.waitedMinutes} min',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/token/${token.id}'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(14)),
                child: FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(token.label,
                        style: AppText.labelLarge.copyWith(
                            color: completed || status.isOpenForPatient ? AppColors.primary : AppColors.textSecondary,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Fmt.shortDay(token.date), style: AppText.labelMedium.copyWith(fontWeight: FontWeight.w700)),
                  Text(sub, style: AppText.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: Gap.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Text(chip, style: AppText.labelSmall.copyWith(color: fg, fontSize: 11, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Upcoming bookings (PRD D-42, boards W-26 and W-26b): tokens booked for a later day, per doctor.
/// View only: check-in still happens on the day (BW-5).
///
/// One load covers the whole window (tomorrow up to the longest booking window), so the
/// "Bookings per day" bars and every day's list come from the same answer.
final _upcomingProvider = FutureProvider.autoDispose.family<List<QueueToken>, (String, String, String)>((ref, a) {
  ref.watch(repoTickProvider); // reload when the backend changes
  return ref.watch(repositoryProvider).loadTokens(a.$1, a.$2, a.$3);
});

class UpcomingScreen extends ConsumerStatefulWidget {
  const UpcomingScreen(this.clinicId, {super.key});
  final String clinicId;

  @override
  ConsumerState<UpcomingScreen> createState() => _UpcomingScreenState();
}

class _UpcomingScreenState extends ConsumerState<UpcomingScreen> {
  late final DateTime _today = parseDayKey(dayKey(pktNow()));
  late String _date = dayKey(_today.add(const Duration(days: 1)));

  static const _mutedBar = Color(0xFFC6D8D2);

  @override
  Widget build(BuildContext context) {
    final doctors = ref.watch(allDoctorsProvider(widget.clinicId));
    // Tomorrow up to the longest booking window of this clinic's doctors (default 7).
    final window = doctors.isEmpty ? 7 : doctors.map((d) => d.bookingWindowDays).reduce((a, b) => a > b ? a : b).clamp(1, 60);
    final days = [for (var i = 1; i <= window; i++) dayKey(_today.add(Duration(days: i)))];
    final key = (widget.clinicId, days.first, days.last);
    final tokens = ref.watch(_upcomingProvider(key));

    return ClinicPage(
      title: 'Upcoming bookings',
      subtitle: 'Tokens booked for a later day. Patients are checked in on the day itself.',
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, d) in days.indexed) _DayPill(i == 0 ? 'Tomorrow' : DateFormat('EEE d MMM').format(parseDayKey(d)), small: i == 0 ? DateFormat('EEE d').format(parseDayKey(d)) : null, selected: d == _date, onTap: () => setState(() => _date = d)),
        ]),
        const SizedBox(height: 18),
        tokens.when(
          loading: () => const Shimmer(height: 220),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(_upcomingProvider(key))),
          data: (all) {
            final list = all.where((t) => t.token.date == _date).toList();
            if (list.isEmpty) return _empty();
            final active = list.where((t) => t.token.status != TokenStatus.cancelled).toList();
            final cancelled = list.length - active.length;
            final perDay = [for (final d in days) all.where((t) => t.token.date == d && t.token.status != TokenStatus.cancelled).length];
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _charts(days, perDay),
              const SizedBox(height: 18),
              Text('${DateFormat('EEEE, d MMM').format(parseDayKey(_date))} · ${active.length} booked${cancelled > 0 ? ' · $cancelled cancelled' : ''}',
                  style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w600)),
              for (final d in doctors)
                if (list.any((t) => t.token.doctorId == d.id)) ...[
                  const SizedBox(height: 14),
                  _DoctorDay(doctor: d, tokens: list.where((t) => t.token.doctorId == d.id).toList()),
                ],
              const SizedBox(height: 14),
              Text('View only. To check a patient in, use the token code on the day itself.', style: ClinicText.small.copyWith(fontSize: 13)),
            ]);
          },
        ),
      ],
    );
  }

  Widget _empty() => Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Panel(
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
            child: SizedBox(
              width: double.infinity,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: LightColors.primaryContainer, shape: BoxShape.circle),
                  child: const Icon(Icons.event_available_rounded, size: 26, color: AppColors.primary),
                ),
                const SizedBox(height: 10),
                Text('No bookings yet', style: AppText.titleMedium.copyWith(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text('No bookings for ${DateFormat('EEEE, d MMM').format(parseDayKey(_date))} yet.\nNew bookings from the app show up here.',
                    textAlign: TextAlign.center, style: AppText.bodyMedium.copyWith(height: 1.5)),
              ]),
            ),
          ),
        ),
      );

  Widget _charts(List<String> days, List<int> perDay) {
    final followUps = ref.watch(followUpsProvider(widget.clinicId)).where((f) => f.dueDate == _date).toList();
    final booked = followUps.where((f) => f.status == FollowUpStatus.booked).length;
    final left = followUps.length - booked;
    final dayName = DateFormat('EEE d MMM').format(parseDayKey(_date));
    final total = perDay.fold<int>(0, (a, b) => a + b);
    final most = perDay.fold<int>(1, math.max);

    final donut = Panel(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(children: [
        Semantics(
          image: true,
          label: followUps.isEmpty ? 'No follow-ups on $dayName' : '$booked of ${followUps.length} follow-ups booked on $dayName',
          child: ExcludeSemantics(
            child: SizedBox.square(
              dimension: 132,
              child: CustomPaint(
                painter: _DonutPainter(followUps.isEmpty ? 0 : booked / followUps.length),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text.rich(TextSpan(style: ClinicText.big(26, color: LightColors.textPrimary), children: [
                      TextSpan(text: followUps.isEmpty ? '0' : '$booked'),
                      if (followUps.isNotEmpty) TextSpan(text: ' of ${followUps.length}', style: AppText.labelLarge.copyWith(fontSize: 15, color: LightColors.textSecondary, fontWeight: FontWeight.w600)),
                    ])),
                    Text(followUps.isEmpty ? 'none' : 'booked', style: ClinicText.small.copyWith(fontSize: 11)),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Follow-ups on $dayName', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('Patients you asked to come back that day. Changes with the day you pick.', style: ClinicText.small.copyWith(fontSize: 13)),
            const SizedBox(height: 12),
            _legend(ClinicColors.lime, 'Booked', booked),
            const SizedBox(height: 6),
            _legend(LightColors.border, 'Not booked yet', left),
          ]),
        ),
      ]),
    );

    final bars = Panel(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('Bookings per day', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700))),
          Text('Next ${days.length} days · $total booked', style: ClinicText.small),
        ]),
        const SizedBox(height: 10),
        Semantics(
          image: true,
          label: 'Bookings per day: ${[for (final (i, d) in days.indexed) '${DateFormat('EEE').format(parseDayKey(d))} ${perDay[i]}'].join(', ')}',
          child: ExcludeSemantics(
            child: SizedBox(
              height: 128,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final (i, d) in days.indexed)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text('${perDay[i]}', style: ClinicText.small.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: d == _date ? AppColors.primary : LightColors.textSecondary)),
                        const SizedBox(height: 4),
                        Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 34),
                          height: math.max(4, 84 * perDay[i] / most),
                          decoration: BoxDecoration(
                            color: d == _date ? AppColors.primary : _mutedBar,
                            borderRadius: const BorderRadius.only(topLeft: Radius.circular(8), topRight: Radius.circular(8), bottomLeft: Radius.circular(4), bottomRight: Radius.circular(4)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(DateFormat('EEE').format(parseDayKey(d)),
                            style: ClinicText.small.copyWith(fontSize: 12, fontWeight: d == _date ? FontWeight.w700 : FontWeight.w500)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ]),
    );

    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 820
          ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: donut), const SizedBox(width: 16), Expanded(child: bars)]))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [donut, const SizedBox(height: 16), bars]),
    );
  }

  Widget _legend(Color color, String label, int n) => Row(children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: AppText.bodyMedium.copyWith(color: LightColors.textPrimary))),
        Text('$n', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700)),
      ]);
}

/// The day buttons: "Tomorrow  Sat 21" first, then "Sun 22 Nov".
class _DayPill extends StatelessWidget {
  const _DayPill(this.label, {required this.selected, required this.onTap, this.small});
  final String label;
  final String? small;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: small == null ? label : '$label, $small',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: selected ? AppColors.primary : LightColors.surface,
          shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.primary : LightColors.border)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(
              height: 38,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                Text(label, style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w600, color: selected ? AppColors.onPrimary : LightColors.textPrimary)),
                if (small != null) ...[
                  const SizedBox(width: 6),
                  Text(small!, style: ClinicText.small.copyWith(fontSize: 12, color: selected ? AppColors.onPrimaryMuted : LightColors.textSecondary)),
                ],
                ]),
              ),
            ),
          ),
        ),
      );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.fraction);
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 48);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..color = LightColors.border;
    canvas.drawArc(rect, 0, math.pi * 2, false, ring);
    if (fraction > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction.clamp(0, 1), false, ring..color = ClinicColors.lime);
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.fraction != fraction;
}

class _DoctorDay extends StatelessWidget {
  const _DoctorDay({required this.doctor, required this.tokens});
  final Doctor doctor;
  final List<QueueToken> tokens;

  @override
  Widget build(BuildContext context) {
    final sorted = [...tokens]..sort((a, b) => a.token.number.compareTo(b.token.number));
    final booked = sorted.where((t) => t.token.status != TokenStatus.cancelled).length;
    return Panel(
      radius: 16,
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(children: [
            Av(doctor.name, size: 36),
            const SizedBox(width: 12),
            Expanded(child: Text('${doctor.name} (${doctor.tokenPrefix})', style: AppText.titleSmall.copyWith(fontSize: 16, fontWeight: FontWeight.w800))),
            CChip.tint('$booked of ${doctor.maxTokensPerDay} booked'),
          ]),
        ),
        SimpleTable(
          columns: const [
            TableColumn('Token', flex: 2),
            TableColumn('Patient', flex: 6),
            TableColumn('Source', flex: 2),
            TableColumn('Booked', flex: 3),
            TableColumn('Status', flex: 4),
          ],
          rows: [
            for (final t in sorted)
              [
                Text(t.token.label, style: AppText.labelMedium.copyWith(color: AppColors.primary, fontWeight: FontWeight.w800)),
                Text(t.token.patientSnapshot.name, style: AppText.labelMedium),
                Text(t.source.label, style: AppText.bodyMedium),
                Text(Fmt.dateTime(t.token.createdAt), style: ClinicText.body),
                if (t.token.status == TokenStatus.cancelled)
                  CChip.red('Cancelled${t.cancelReason == null ? '' : ' · ${t.cancelReason}'}')
                else
                  TokenStatusChip(t.token.status),
              ],
          ],
        ),
      ]),
    );
  }
}

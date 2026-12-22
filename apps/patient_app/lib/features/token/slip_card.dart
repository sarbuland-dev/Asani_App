import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../clinic/clinic_card.dart' show clinicInitials;

/// Everything printed on a token slip. Plain values, so a slip can also be
/// saved on the phone and drawn without internet (D-74).
class SlipData {
  const SlipData({
    required this.tokenId,
    required this.label,
    required this.date,
    required this.bookedAt,
    required this.patientName,
    required this.relation,
    required this.isSelf,
    required this.age,
    required this.gender,
    required this.doctorName,
    required this.clinicName,
    required this.clinicAddress,
    required this.session,
    this.cancelled = false,
  });

  factory SlipData.of(Token token, Doctor doctor, Clinic clinic) {
    final p = token.patientSnapshot;
    final schedule = doctor.scheduleOn(parseDayKey(token.date));
    return SlipData(
      tokenId: token.id,
      label: token.label,
      date: token.date,
      bookedAt: token.createdAt,
      patientName: p.name,
      relation: p.relation.label,
      isSelf: p.relation == Relation.self,
      age: p.age(),
      gender: p.gender.short,
      doctorName: doctor.name,
      clinicName: clinic.name,
      clinicAddress: clinic.address,
      session: schedule == null ? '—' : Fmt.timeRange(schedule),
      cancelled: token.status == TokenStatus.cancelled,
    );
  }

  factory SlipData.fromJson(Map<String, dynamic> m) => SlipData(
        tokenId: m['tokenId'] as String,
        label: m['label'] as String,
        date: m['date'] as String,
        bookedAt: DateTime.fromMillisecondsSinceEpoch(m['bookedAt'] as int),
        patientName: m['patientName'] as String,
        relation: m['relation'] as String,
        isSelf: m['isSelf'] as bool,
        age: m['age'] as int?,
        gender: m['gender'] as String,
        doctorName: m['doctorName'] as String,
        clinicName: m['clinicName'] as String,
        clinicAddress: m['clinicAddress'] as String,
        session: m['session'] as String,
      );

  Map<String, Object?> toJson() => {
        'tokenId': tokenId,
        'label': label,
        'date': date,
        'bookedAt': bookedAt.millisecondsSinceEpoch,
        'patientName': patientName,
        'relation': relation,
        'isSelf': isSelf,
        'age': age,
        'gender': gender,
        'doctorName': doctorName,
        'clinicName': clinicName,
        'clinicAddress': clinicAddress,
        'session': session,
      };

  final String tokenId, label, date, patientName, relation, gender, doctorName, clinicName, clinicAddress, session;
  final DateTime bookedAt;
  final int? age;
  final bool isSelf, cancelled;

  String get patientLine => '$patientName${isSelf ? '' : ' · $relation'}${age == null ? '' : ' · $age $gender'}';
}

/// The small status label on a slip: text, background, text colour.
typedef SlipPill = (String, Color, Color);

/// The slip itself (also what Share / Save turns into an image).
class SlipCard extends StatelessWidget {
  /// [pill] is left out on a saved slip: its status could be out of date.
  const SlipCard({super.key, required this.data, this.pill});

  /// A slip for a token that is loaded now, with its status.
  factory SlipCard.live(Token token, Doctor doctor, Clinic clinic, {Key? key}) {
    final isToday = token.date == dayKey(pktNow());
    final SlipPill pill = token.status == TokenStatus.cancelled
        ? ('Cancelled', AppColors.dangerContainer, AppColors.dangerText)
        : token.status.isActive
            ? (isToday ? '● Live' : Fmt.relativeDay(token.date), AppColors.primaryContainer, AppColors.accent)
            : (token.status.label, AppColors.muted, AppColors.textSecondary);
    return SlipCard(key: key, data: SlipData.of(token, doctor, clinic), pill: pill);
  }

  final SlipData data;
  final SlipPill? pill;

  @override
  Widget build(BuildContext context) {
    final cancelled = data.cancelled;
    final faded = cancelled ? 0.45 : 1.0;

    Widget row(String k, String v, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: AppColors.border))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: AppText.bodyMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Text(v,
                  textAlign: TextAlign.right,
                  style: AppText.labelMedium.copyWith(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
            ),
          ]),
        );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.14), blurRadius: 32, offset: const Offset(0, 16))],
      ),
      child: Stack(clipBehavior: Clip.none, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: cancelled ? AppColors.raised : AppColors.fill, borderRadius: BorderRadius.circular(14)),
                child: Text(clinicInitials(data.clinicName),
                    style: AppText.labelLarge.copyWith(color: cancelled ? AppColors.textSecondary : AppColors.onFill, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(data.clinicName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.labelLarge.copyWith(
                          fontWeight: FontWeight.w700, color: cancelled ? AppColors.textSecondary : AppColors.textPrimary)),
                  Text(data.clinicAddress, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 12)),
                ]),
              ),
              if (pill case (final text, final background, final colour)) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text(text, style: AppText.labelSmall.copyWith(color: colour, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ],
            ]),
          ),
          const _TearLine(),
          Opacity(
            opacity: faded,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
              child: Column(children: [
                Text('TOKEN', style: AppText.overline.copyWith(fontSize: 11, letterSpacing: 1.6, color: AppColors.textSecondary)),
                FittedBox(
                  child: Text(data.label,
                      style: AppText.displaySmall.copyWith(
                          fontSize: 64, fontWeight: FontWeight.w800, height: 1.05, color: cancelled ? AppColors.textSecondary : AppColors.accent)),
                ),
                Text('Booked at ${DateFormat('h:mm a').format(data.bookedAt)}', style: AppText.labelSmall.copyWith(fontSize: 12)),
              ]),
            ),
          ),
          Opacity(
            opacity: cancelled ? 0.7 : 1,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(16)),
              child: Column(children: [
                row('Patient', data.patientLine),
                row('Doctor', data.doctorName),
                row('Date', Fmt.shortDay(data.date)),
                row('Session', data.session, last: true),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            child: Row(children: [
              Expanded(child: Text('Asani token slip', style: AppText.labelSmall.copyWith(fontSize: 12))),
              AsaniMark(size: 18, color: AppColors.dark ? AppColors.cream : AppColors.primary),
              const SizedBox(width: 6),
              Text('asani',
                  style: AppText.labelLarge.copyWith(
                      fontWeight: FontWeight.w800, color: cancelled ? AppColors.textSecondary : AppColors.accent)),
            ]),
          ),
        ]),
        if (cancelled)
          Positioned(
            left: 0,
            right: 0,
            top: 120,
            child: Center(
              child: Transform.rotate(
                angle: -0.21,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.82),
                    border: Border.all(color: AppColors.danger, width: 4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('CANCELLED',
                      style: AppText.headline.copyWith(color: AppColors.danger, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 3.6)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Dashed tear line with half-circle notches on both sides (board P5c).
class _TearLine extends StatelessWidget {
  const _TearLine();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 22,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: LayoutBuilder(builder: (context, c) {
                final n = (c.maxWidth / 10).floor();
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [for (var i = 0; i < n; i++) Container(width: 5, height: 2, color: AppColors.border)],
                );
              }),
            ),
          ),
          Positioned(left: -11, top: 0, child: _notch()),
          Positioned(right: -11, top: 0, child: _notch()),
        ]),
      );

  Widget _notch() => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: AppColors.background, shape: BoxShape.circle),
      );
}

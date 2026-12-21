import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// "3 h 40 m" / "40 m".
String _span(int minutes) => minutes >= 60 ? '${minutes ~/ 60} h ${minutes % 60} m' : '$minutes m';

/// Board P3 S-07 "Clinic hours" card (D-101): today's hours as a bead ring, the time left to close, an Open / Closed
/// chip and a way to open the whole week. Shown only when the clinic has set its hours (W-19b).
class ClinicHoursCard extends StatefulWidget {
  const ClinicHoursCard({super.key, required this.clinic, required this.now});
  final Clinic clinic;
  final DateTime now;

  @override
  State<ClinicHoursCard> createState() => _ClinicHoursCardState();
}

class _ClinicHoursCardState extends State<ClinicHoursCard> {
  bool _week = false;

  @override
  Widget build(BuildContext context) {
    final clinic = widget.clinic;
    final now = widget.now;
    final minute = now.hour * 60 + now.minute;
    final today = clinic.hours[weekdayKey(now)];

    var mode = RingMode.leave;
    var centre = 'Off';
    var label = '';
    var chip = 'Closed now';
    var open = false;
    var line1 = 'Closed today';
    String? line2;
    var jumma = false;
    if (today != null) {
      jumma = today.breaks.any((b) => b.kind == BreakKind.jumma);
      line1 = 'Today · ${Fmt.timeRange(today)}';
      final brk = today.breakAt(minute);
      if (minute < today.startMinutes) {
        mode = RingMode.notStarted;
        centre = 'Shut';
        label = 'OPENS ${Fmt.time(today.start)}';
        line2 = 'Opens in ${_span(today.startMinutes - minute)}';
      } else if (minute >= today.endMinutes) {
        mode = RingMode.ended;
        centre = 'Shut';
        label = 'TODAY';
        line2 = 'Closed for today';
      } else if (brk != null) {
        mode = RingMode.onBreak;
        final left = brk.endMinutes - minute;
        centre = '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
        label = 'BACK IN';
        chip = 'On break';
        line2 = '${brk.kind.label} until ${Fmt.time(brk.end)}';
      } else {
        mode = RingMode.running;
        open = true;
        chip = 'Open now';
        final left = today.endMinutes - minute;
        centre = '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
        label = 'LEFT';
        line2 = 'Closes in ${_span(left)}';
      }
    } else {
      for (var i = 1; i <= 7; i++) {
        final d = now.add(Duration(days: i));
        final h = clinic.hours[weekdayKey(d)];
        if (h != null) {
          line2 = 'Opens ${i == 1 ? 'tomorrow' : _dayNames[d.weekday - 1]} at ${Fmt.time(h.start)}';
          break;
        }
      }
    }

    final (chipBg, chipFg) = open
        ? (AppColors.successContainer, AppColors.successText)
        : mode == RingMode.onBreak
            ? (AppColors.warningContainer, AppColors.warningText)
            : (AppColors.raised, AppColors.textSecondary);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppColors.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Clinic hours', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(Radii.pill)),
            child: Text(open ? '● $chip' : chip, style: AppText.labelSmall.copyWith(color: chipFg, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          DoctorRing(
            start: today?.startMinutes ?? 0,
            end: today?.endMinutes ?? 0,
            breaks: [for (final b in today?.breaks ?? const <DayBreak>[]) RingBreak(b.startMinutes, b.endMinutes, jumma: b.kind == BreakKind.jumma)],
            nowMinutes: minute,
            mode: mode,
            centerText: centre,
            centerLabel: label,
            numbers: const [9, 12, 3, 6],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(line1, style: AppText.labelMedium.copyWith(fontWeight: FontWeight.w700)),
              if (line2 != null) ...[const SizedBox(height: 2), Text(line2, style: AppText.labelSmall)],
              if (jumma) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFFFFF8EA), border: Border.all(color: const Color(0xFFE7D7B5)), borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text('Jumma break', style: AppText.labelSmall.copyWith(color: const Color(0xFF7A5A22), fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ],
            ]),
          ),
        ]),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _week = !_week),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text(_week ? 'Hide days ˄' : 'All days ›', style: AppText.labelMedium.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _week
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 6),
                  for (final line in clinic.hoursLines) _DayLine(line: line, today: _isToday(line, now)),
                ])
              : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }

  /// "Mon–Sat · …" lines hold today when today's short name falls inside the range.
  bool _isToday(String line, DateTime now) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final days = line.split(' · ').first;
    final parts = days.split('–');
    final a = names.indexOf(parts.first);
    final b = names.indexOf(parts.last);
    final i = now.weekday - 1;
    return a >= 0 && b >= 0 && i >= a && i <= b;
  }
}

class _DayLine extends StatelessWidget {
  const _DayLine({required this.line, required this.today});
  final String line;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final at = line.indexOf(' · ');
    final days = at < 0 ? line : line.substring(0, at);
    final hours = at < 0 ? '' : line.substring(at + 3);
    final color = hours == 'Closed' ? AppColors.textSecondary : (today ? AppColors.accent : AppColors.textPrimary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(width: 78, child: Text(days, style: AppText.labelSmall.copyWith(color: color, fontWeight: today ? FontWeight.w800 : FontWeight.w600))),
        Expanded(child: Text(hours, style: AppText.labelSmall.copyWith(color: color, fontWeight: today ? FontWeight.w800 : FontWeight.w500))),
      ]),
    );
  }
}

import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/providers.dart';
import '../doctors/week_schedule.dart';

/// D-92: the clinic's opening hours, one open and close time per day (or closed). Patients see them on the
/// clinic page in the app. Information only: booking still follows the doctors' timings.
class ClinicHoursCard extends ConsumerStatefulWidget {
  const ClinicHoursCard({super.key, required this.clinicId, required this.hours, required this.canSave});
  final String clinicId;
  final Map<String, DaySchedule?> hours;
  final bool canSave;

  @override
  ConsumerState<ClinicHoursCard> createState() => _ClinicHoursCardState();
}

class _ClinicHoursCardState extends ConsumerState<ClinicHoursCard> {
  late Map<String, DaySchedule?> _hours = _full(widget.hours);

  static Map<String, DaySchedule?> _full(Map<String, DaySchedule?> h) => {for (final k in weekdayKeys) k: h[k]};

  bool get _changed {
    final saved = _full(widget.hours);
    return weekdayKeys.any((k) => saved[k]?.start != _hours[k]?.start || saved[k]?.end != _hours[k]?.end);
  }

  Future<void> _save() => runAction(
        context,
        () => ref.read(repositoryProvider).updateClinicSettings(widget.clinicId, hours: _hours),
        success: 'Clinic hours saved. Patients see them on your clinic page.',
      );

  @override
  void didUpdateWidget(ClinicHoursCard old) {
    super.didUpdateWidget(old);
    // Saved elsewhere (another tab): show what is stored, unless the receptionist is in the middle of editing.
    if (!_changed) _hours = _full(widget.hours);
  }

  @override
  Widget build(BuildContext context) => Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Clinic hours', style: ClinicText.cardTitle),
          const SizedBox(height: 4),
          Text(
            'When your clinic is open. Patients see this on your clinic page. Click a day to change it. '
            'Booking still follows each doctor\'s timings.',
            style: ClinicText.small,
          ),
          const SizedBox(height: 16),
          WeekSchedule(schedule: _hours, forClinic: true, original: _full(widget.hours), onChanged: (h) => setState(() => _hours = h)),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: widget.canSave && _changed ? _save : null, child: const Text('Save hours')),
          ),
        ]),
      );
}

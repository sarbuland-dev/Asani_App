import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/clinic_kit.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// The follow-up question and the Set follow-up panel (boards W-10b and W-10c, D-85).

enum FollowUpAnswer { yes, no }

/// Tokens whose follow-up was set, or declined, so Next does not ask again (D-85).
class FollowUpHandled extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};
  void add(String tokenId) => state = {...state, tokenId};
}

final followUpHandledProvider = NotifierProvider<FollowUpHandled, Set<String>>(FollowUpHandled.new);

Doctor? _doctorOf(WidgetRef ref, QueueToken t) =>
    ref.read(repositoryProvider).doctors(t.token.clinicId, includeInactive: true).where((d) => d.id == t.token.doctorId).firstOrNull;

String _who(QueueToken t, Doctor? d) => [t.label, t.token.patientSnapshot.name, if (d != null) d.name].join(' · ');

const _white = Colors.white;
const _faint = Color(0xFF9AA39F);

// ------------------------------------------------------------------ question

/// Asked when Next patient is pressed and no follow-up was set for this visit (W-10c, step 1).
/// Returns null when the receptionist cancels: the patient stays "Now serving".
Future<FollowUpAnswer?> showFollowUpQuestion(BuildContext context, WidgetRef ref, QueueToken t) {
  final first = t.token.patientSnapshot.name.trim().split(RegExp(r'\s+')).first;
  final doctor = _doctorOf(ref, t);
  return showDialog<FollowUpAnswer>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: _white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 28, 26, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: _IconTile(size: 56, radius: 17, icon: Icons.event_repeat_rounded)),
            const SizedBox(height: 14),
            Text('Does $first need a follow-up?',
                textAlign: TextAlign.center, style: AppText.titleLarge.copyWith(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
            const SizedBox(height: 6),
            Text('Ask the doctor before you call the next patient.', textAlign: TextAlign.center, style: AppText.bodyMedium),
            const SizedBox(height: 4),
            Text(_who(t, doctor), textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(color: _faint)),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: ClinicColors.lime,
                  foregroundColor: ClinicColors.limeInk,
                  textStyle: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
              onPressed: () => Navigator.pop(ctx, FollowUpAnswer.yes),
              icon: const Icon(Icons.event_repeat_rounded, size: 20),
              label: const Text('Yes, set follow-up'),
            ),
            const SizedBox(height: 10),
            // Focus starts here, so a quick Enter never creates a follow-up by mistake.
            _FocusRing(
              child: FilledButton(
                autofocus: true,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), textStyle: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
                onPressed: () => Navigator.pop(ctx, FollowUpAnswer.no),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [Text('No, call next patient'), SizedBox(width: 6), Icon(Icons.chevron_right_rounded, size: 20)]),
              ),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Kbd('Enter'),
              const SizedBox(width: 6),
              Text('= No, call next (focus starts here)', style: AppText.labelSmall.copyWith(fontSize: 11)),
            ]),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary, textStyle: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
            ),
            Text('Stays on ${t.label}. Nothing changes.', textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(fontSize: 11, color: _faint)),
          ]),
        ),
      ),
    ),
  );
}

/// A lime ring around the button that has the focus (board: 3 px, 3 px away).
class _FocusRing extends StatefulWidget {
  const _FocusRing({required this.child});
  final Widget child;

  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (v) => setState(() => _focused = v),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _focused ? ClinicColors.lime : Colors.transparent, width: 3),
          ),
          child: widget.child,
        ),
      );
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.size, required this.radius, required this.icon});
  final double size;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: ClinicColors.lime, borderRadius: BorderRadius.circular(radius)),
        child: Icon(icon, color: ClinicColors.limeInk, size: size * 0.46),
      );
}

// --------------------------------------------------------------- set follow-up

/// C-09: Set follow-up (board W-10b). With [beforeNext] (W-10c, step 2) it also reminds
/// the receptionist and the button reads "Save and call next". Returns true when saved.
Future<bool> showFollowUpDialog(BuildContext context, WidgetRef ref, QueueToken t, {bool beforeNext = false}) async {
  final doctor = _doctorOf(ref, t);
  final note = TextEditingController();
  final due = ValueNotifier<DateTime>(_firstWorking(doctor, parseDayKey(dayKey(pktNow())).add(const Duration(days: 7))));
  final first = t.token.patientSnapshot.name.trim().split(RegExp(r'\s+')).first;
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: _white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 500, maxHeight: MediaQuery.sizeOf(ctx).height * 0.92),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
            decoration: const BoxDecoration(color: ClinicColors.limeTint, border: Border(bottom: BorderSide(color: ClinicColors.limeSoft))),
            child: Row(children: [
              _IconTile(size: 42, radius: 13, icon: Icons.event_repeat_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Set follow-up', style: AppText.titleLarge.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: ClinicColors.limeInk)),
                  Text(_who(t, doctor), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 12.5, color: ClinicColors.limeText)),
                ]),
              ),
              IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (beforeNext) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                    decoration: BoxDecoration(
                        color: const Color(0xFFF7FEE7), borderRadius: BorderRadius.circular(14), border: Border.all(color: ClinicColors.limeSoft)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.info_outline_rounded, size: 18, color: ClinicColors.limeText),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(TextSpan(style: AppText.bodyMedium.copyWith(fontSize: 13, color: ClinicColors.limeText, height: 1.45), children: const [
                          TextSpan(text: 'Remember: ', style: TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(text: 'ask the patient to come back on this date. After you save, the next patient is called.'),
                        ])),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                ],
                _ReturnDatePicker(doctor: doctor, due: due),
                const SizedBox(height: 14),
                Text.rich(TextSpan(style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700), children: [
                  const TextSpan(text: 'Note '),
                  TextSpan(text: '(optional)', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w500, color: AppColors.textSecondary)),
                ])),
                const SizedBox(height: 8),
                TextField(controller: note, maxLength: 40, decoration: const InputDecoration(hintText: 'e.g. Review', counterText: '')),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final s in const ['Review', 'BP check', 'Sugar test', 'Bring reports'])
                    ActionChip(
                      label: Text(s),
                      backgroundColor: AppColors.cream,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      onPressed: () => note.text = s,
                    ),
                ]),
                const SizedBox(height: 6),
                Text('Short and not medical. No diagnosis or medicine names.', style: ClinicText.small),
                if (!beforeNext) ...[
                  const SizedBox(height: 10),
                  Text(
                    t.source == TokenSource.app
                        ? '$first has the app: reminder the day before and on the day.'
                        : '$first has no app. Call from the Follow-ups list: ${Fmt.phone(t.token.patientSnapshot.phone)}.',
                    style: ClinicText.small,
                  ),
                ],
              ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.cream))),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              const SizedBox(width: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: ClinicColors.lime, foregroundColor: ClinicColors.limeInk),
                onPressed: () async {
                  final ok = await runAction(ctx, () => ref.read(repositoryProvider).setFollowUp(t.id, dayKey(due.value), note: note.text));
                  if (ok && ctx.mounted) Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(beforeNext ? 'Save and call next' : 'Save follow-up'),
              ),
            ]),
          ),
        ]),
      ),
    ),
  );
  note.dispose();
  final date = due.value;
  due.dispose();
  if (saved == true && context.mounted) {
    ref.read(followUpHandledProvider.notifier).add(t.id);
    if (!beforeNext) showSnack(context, 'Follow-up set for ${t.token.patientSnapshot.name} · ${DateFormat('EEE d MMM').format(date)}.');
  }
  return saved == true;
}

/// The first day from [from] on that the doctor works and is not on leave.
DateTime _firstWorking(Doctor? d, DateTime from) {
  var day = from;
  for (var i = 0; i < 60 && _isOff(d, day); i++) {
    day = day.add(const Duration(days: 1));
  }
  return day;
}

bool _isOff(Doctor? d, DateTime day) => d != null && (d.onLeave(day) || d.scheduleOn(day) == null);

// ------------------------------------------------------------------- calendar

class _ReturnDatePicker extends StatefulWidget {
  const _ReturnDatePicker({required this.doctor, required this.due});
  final Doctor? doctor;
  final ValueNotifier<DateTime> due;

  @override
  State<_ReturnDatePicker> createState() => _ReturnDatePickerState();
}

class _ReturnDatePickerState extends State<_ReturnDatePicker> {
  static const _presets = <(String, int)>[('3 days', 3), ('1 week', 7), ('2 weeks', 14), ('1 month', 30)];
  static const _mutedDay = Color(0xFFC9C2B0);

  late final DateTime _today = parseDayKey(dayKey(pktNow()));
  late DateTime _month = DateTime(widget.due.value.year, widget.due.value.month);

  DateTime get _last => _today.add(const Duration(days: 365));

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _presetDate(int days) => _firstWorking(widget.doctor, _today.add(Duration(days: days)));

  String? _presetLabel(DateTime d) {
    for (final p in _presets) {
      if (_same(_presetDate(p.$2), d)) return p.$1;
    }
    return null;
  }

  void _pick(DateTime d) {
    widget.due.value = d;
    setState(() => _month = DateTime(d.year, d.month));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime>(
        valueListenable: widget.due,
        builder: (context, due, _) => ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: DecoratedBox(
            decoration: BoxDecoration(color: _white, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _header(),
              Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: _presetRow(due)),
              Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 4), child: _grid(due)),
              _legend(),
              _summary(due),
            ]),
          ),
        ),
      );

  Widget _header() {
    final canBack = DateTime(_month.year, _month.month).isAfter(DateTime(_today.year, _today.month));
    final canNext = DateTime(_month.year, _month.month + 1).isBefore(_last);
    Widget arrow(IconData icon, String label, VoidCallback? onTap) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: AppColors.onPrimary.withValues(alpha: onTap == null ? 0.05 : 0.1), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 20, color: AppColors.onPrimary.withValues(alpha: onTap == null ? 0.4 : 1)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF00221F), AppColors.primary])),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('PICK A RETURN DATE', style: ClinicText.caps.copyWith(fontSize: 10.5, color: ClinicColors.lime)),
            Text(DateFormat('MMMM y').format(_month), style: AppText.titleMedium.copyWith(fontSize: 17, color: AppColors.onPrimary, fontWeight: FontWeight.w700)),
          ]),
        ),
        arrow(Icons.chevron_left_rounded, 'Previous month', canBack ? () => setState(() => _month = DateTime(_month.year, _month.month - 1)) : null),
        const SizedBox(width: 8),
        arrow(Icons.chevron_right_rounded, 'Next month', canNext ? () => setState(() => _month = DateTime(_month.year, _month.month + 1)) : null),
      ]),
    );
  }

  Widget _presetRow(DateTime due) => Row(children: [
        for (final (i, p) in _presets.indexed) ...[
          if (i > 0) const SizedBox(width: 7),
          Expanded(child: _preset(p.$1, _presetDate(p.$2), due)),
        ],
      ]);

  Widget _preset(String label, DateTime date, DateTime due) {
    final on = _same(date, due);
    final text = DateFormat(date.month == _today.month ? 'EEE d' : 'EEE d MMM').format(date);
    return Semantics(
      button: true,
      selected: on,
      label: '$label, $text',
      excludeSemantics: true,
      onTap: () => _pick(date),
      child: GestureDetector(
        onTap: () => _pick(date),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: on ? ClinicColors.lime : _white,
            borderRadius: BorderRadius.circular(12),
            border: on ? null : Border.all(color: AppColors.border, width: 1.5),
            boxShadow: on ? const [BoxShadow(color: ClinicColors.limeTint, spreadRadius: 3)] : null,
          ),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (on) ...[const Icon(Icons.check_rounded, size: 14, color: ClinicColors.limeInk), const SizedBox(width: 4)],
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.labelMedium.copyWith(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w700, color: on ? ClinicColors.limeInk : AppColors.textPrimary)),
              ),
            ]),
            Text(text, maxLines: 1, style: AppText.labelSmall.copyWith(fontSize: 10.5, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? ClinicColors.limeInk : AppColors.textSecondary)),
          ]),
        ),
      ),
    );
  }

  Widget _grid(DateTime due) {
    final first = DateTime(_month.year, _month.month);
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final lead = first.weekday - 1;
    final cells = lead + days;
    final total = (cells / 7).ceil() * 7;
    const names = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

    Widget cell(int index) {
      if (index < lead) return const SizedBox.shrink();
      final dayNo = index - lead + 1;
      if (dayNo > days) {
        return Center(child: Text('${dayNo - days}', style: AppText.labelSmall.copyWith(fontSize: 12, color: _mutedDay)));
      }
      final d = DateTime(_month.year, _month.month, dayNo);
      final isToday = _same(d, _today);
      final past = !d.isAfter(_today);
      final off = !past && _isOff(widget.doctor, d);
      final selected = _same(d, due);
      final tooFar = d.isAfter(_last);
      final enabled = !past && !off && !tooFar;
      final tag = selected ? _presetLabel(d)?.toUpperCase() : null;

      BoxDecoration? deco;
      var color = AppColors.textPrimary;
      var weight = FontWeight.w600;
      var size = 14.0;
      if (selected) {
        deco = BoxDecoration(color: ClinicColors.lime, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x5965A30D), blurRadius: 18, offset: Offset(0, 8))]);
        color = ClinicColors.limeInk;
        weight = FontWeight.w800;
        size = 16;
      } else if (off) {
        deco = BoxDecoration(borderRadius: BorderRadius.circular(12), color: const Color(0xFFFEF3E2));
        color = const Color(0xFFB45309);
      } else if (isToday) {
        deco = BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.primary, width: 2));
        color = AppColors.primary;
        weight = FontWeight.w800;
      } else if (past || tooFar) {
        color = _mutedDay;
        weight = FontWeight.w400;
      } else {
        deco = BoxDecoration(color: const Color(0xFFF7FEE7), borderRadius: BorderRadius.circular(12));
      }
      final sub = isToday ? 'TODAY' : (off ? 'OFF' : tag);
      return Semantics(
        button: enabled,
        selected: selected,
        enabled: enabled,
        label: '${DateFormat('EEEE d MMMM').format(d)}${off ? ', doctor not in' : ''}${isToday ? ', today' : ''}',
        excludeSemantics: true,
        onTap: enabled ? () => _pick(d) : null,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          child: GestureDetector(
            onTap: enabled ? () => _pick(d) : null,
            child: Container(
              height: 40,
              decoration: deco,
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('$dayNo', style: AppText.labelMedium.copyWith(fontSize: size, color: color, fontWeight: weight, height: 1.1)),
                if (sub != null) Text(sub, style: AppText.labelSmall.copyWith(fontSize: 8.5, fontWeight: FontWeight.w800, color: color, height: 1)),
              ]),
            ),
          ),
        ),
      );
    }

    return Column(children: [
      Row(children: [
        for (final (i, n) in names.indexed)
          Expanded(
            child: Center(
              child: Text(n, style: AppText.labelSmall.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: i == 6 ? const Color(0xFFB45309) : _faint)),
            ),
          ),
      ]),
      const SizedBox(height: 5),
      for (var row = 0; row < total ~/ 7; row++)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(children: [
            for (var col = 0; col < 7; col++) ...[
              if (col > 0) const SizedBox(width: 5),
              Expanded(child: SizedBox(height: 40, child: cell(row * 7 + col))),
            ],
          ]),
        ),
    ]);
  }

  Widget _legend() {
    Widget item(Widget swatch, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          swatch,
          const SizedBox(width: 5),
          Text(text, style: AppText.labelSmall.copyWith(fontSize: 11.5)),
        ]);
    Widget box({Color? color, Border? border}) =>
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, border: border, borderRadius: BorderRadius.circular(4)));
    final doctorName = widget.doctor?.name.split(' ').take(2).join(' ') ?? 'Doctor';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Wrap(spacing: 14, runSpacing: 4, children: [
        item(box(border: Border.all(color: AppColors.primary, width: 2)), 'Today'),
        item(box(color: ClinicColors.lime), 'Follow-up'),
        item(box(color: const Color(0xFFFCD9B6)), '$doctorName not in'),
      ]),
    );
  }

  Widget _summary(DateTime due) {
    final days = due.difference(_today).inDays;
    final label = _presetLabel(due);
    final away = label != null ? 'in $label' : (days == 1 ? 'tomorrow' : 'in $days days');
    final schedule = widget.doctor?.scheduleOn(due);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: const BoxDecoration(color: ClinicColors.limeTint, border: Border(top: BorderSide(color: ClinicColors.limeSoft))),
      child: Row(children: [
        Container(
          width: 40,
          decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(10), border: Border.all(color: ClinicColors.limeSoft)),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              color: ClinicColors.lime,
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Text(DateFormat('MMM').format(due).toUpperCase(),
                  textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(fontSize: 8.5, fontWeight: FontWeight.w800, color: ClinicColors.limeInk, height: 1.3)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 1, 0, 2),
              child: Text('${due.day}', style: AppText.titleMedium.copyWith(fontSize: 17, fontWeight: FontWeight.w800, height: 1.2)),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${DateFormat('EEEE, d MMMM').format(due)} · $away',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: ClinicColors.limeInk)),
            if (widget.doctor != null)
              Text('${widget.doctor!.name}${schedule == null ? '' : ' · ${Fmt.timeRangeShort(schedule)}'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 12, color: ClinicColors.limeText)),
          ]),
        ),
      ]),
    );
  }
}

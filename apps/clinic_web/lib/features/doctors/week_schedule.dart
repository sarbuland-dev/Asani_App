import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/clinic_kit.dart';

const dayNames = {'mon': 'Monday', 'tue': 'Tuesday', 'wed': 'Wednesday', 'thu': 'Thursday', 'fri': 'Friday', 'sat': 'Saturday', 'sun': 'Sunday'};

/// The time range of a schedule, in minutes of the day (6:00 AM to 11:30 PM, as before).
const _minStart = 6 * 60;
const _maxEnd = 23 * 60 + 30;
const _step = 30;

/// "7h", "7½h" (tiles) or "7h 30m" (big clock).
String _hoursShort(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : (m == 30 ? '$h½h' : '${h}h ${m}m');
}

String _hoursLong(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String _hoursTotal(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h' : (m == 30 ? '$h½' : (minutes / 60).toStringAsFixed(1));
}

/// W-17 (D-95): the week as seven day tiles. Each open day has a 12-hour clock ring (the green arc is the
/// working time), the hours and the length. Off days are dashed with a +. Clicking a tile opens the big
/// clock; clicking an off day offers "Same as `<day>`" or other times.
class WeekSchedule extends StatelessWidget {
  const WeekSchedule({super.key, required this.schedule, required this.onChanged, this.forClinic = false, this.original});
  final Map<String, DaySchedule?> schedule;
  final ValueChanged<Map<String, DaySchedule?>> onChanged;

  /// Clinic opening hours (D-92): the texts say "Open" / "Closed" instead of "Working" / "Day off".
  final bool forClinic;

  /// The schedule as saved. A tile that differs from it shows "Changed" until the user saves.
  final Map<String, DaySchedule?>? original;

  Future<void> _edit(BuildContext context, String day) async {
    var seed = schedule[day];
    if (seed == null) {
      // An off day: offer the hours of other days first (D-95).
      final choice = await showDialog<Object?>(
        context: context,
        builder: (_) => _OffDayDialog(day: day, schedule: schedule, forClinic: forClinic),
      );
      if (choice == null || !context.mounted) return;
      if (choice is DaySchedule) {
        onChanged(Map.of(schedule)..[day] = choice);
        return;
      }
      seed = const DaySchedule('17:00', '21:00');
    }
    final result = await showDialog<Map<String, DaySchedule?>>(
      context: context,
      builder: (_) => _ClockDialog(day: day, schedule: schedule, seed: seed!, forClinic: forClinic),
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final open = schedule.values.whereType<DaySchedule>().toList();
    final total = open.fold<int>(0, (a, s) => a + s.endMinutes - s.startMinutes);
    final today = weekdayKey(pktNow());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: ClinicColors.tint, borderRadius: BorderRadius.circular(999)),
          child: Text(
            open.isEmpty ? (forClinic ? 'Closed all week' : 'No working days') : '${open.length} ${open.length == 1 ? 'day' : 'days'} · ${_hoursTotal(total)} h a week',
            style: ClinicText.small.copyWith(fontWeight: FontWeight.w800, color: AppColors.primary),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, k) in weekdayKeys.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _DayTile(
              day: k,
              value: schedule[k],
              today: k == today,
              changed: original != null && !_same(original![k], schedule[k]),
              forClinic: forClinic,
              onTap: () => _edit(context, k),
            ),
          ),
        ],
      ]),
    ]);
  }
}

bool _same(DaySchedule? a, DaySchedule? b) => a == b;

String _breakChip(DaySchedule s) {
  final kinds = {for (final b in s.breaks) b.kind};
  if (kinds.length == 2) return 'Jumma + lunch';
  return kinds.first == BreakKind.jumma ? 'Jumma break' : 'Lunch';
}

class _DayTile extends StatefulWidget {
  const _DayTile({required this.day, required this.value, required this.today, required this.changed, required this.forClinic, required this.onTap});
  final String day;
  final DaySchedule? value;
  final bool today;
  final bool changed;
  final bool forClinic;
  final VoidCallback onTap;

  @override
  State<_DayTile> createState() => _DayTileState();
}

class _DayTileState extends State<_DayTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.value;
    final name = dayNames[widget.day]!;
    final minutes = s == null ? 0 : s.endMinutes - s.startMinutes;
    final tip = s == null
        ? '$name · ${widget.forClinic ? 'closed' : 'off'}\nClick to ${widget.forClinic ? 'open' : 'set'} this day'
        : '$name\n${Fmt.timeRange(s)} · ${_hoursLong(minutes)}${s.breaks.isEmpty ? '' : '\n${[for (final b in s.breaks) '${b.kind.label} ${Fmt.time(b.start)}–${Fmt.time(b.end)}'].join('\n')}'}\nClick to change';
    final border = widget.today ? AppColors.primary : AppColors.border;
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 250),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Semantics(
          button: true,
          label: '$name: ${s == null ? (widget.forClinic ? 'closed' : 'off') : Fmt.timeRange(s)}. Change',
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
            decoration: BoxDecoration(
              color: widget.today ? const Color(0xFFF6FAF8) : AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border, width: widget.today ? 2 : 1),
              boxShadow: _hover ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 18, offset: const Offset(0, 8))] : const [],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: widget.onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 176),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
                    child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
                      Text(name.substring(0, 3).toUpperCase(),
                          style: ClinicText.small.copyWith(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: widget.today ? AppColors.primary : AppColors.textSecondary)),
                      const SizedBox(height: 6),
                      if (s == null) ...[
                        _OffCircle(),
                        const SizedBox(height: 6),
                        Text(widget.forClinic ? 'Closed' : 'Off', style: ClinicText.small.copyWith(fontWeight: FontWeight.w800)),
                      ] else ...[
                        SizedBox(
                          width: 64,
                          height: 64,
                          child: Stack(alignment: Alignment.center, children: [
                            CustomPaint(size: const Size(64, 64), painter: _RingPainter(s.startMinutes, s.endMinutes, s.breaks)),
                            Text(_hoursShort(minutes), style: AppText.labelMedium.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                          ]),
                        ),
                        const SizedBox(height: 6),
                        Text(Fmt.timeRangeShort(s), textAlign: TextAlign.center, style: AppText.labelMedium.copyWith(fontSize: 13, fontWeight: FontWeight.w800, height: 1.2)),
                        if (s.breaks.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(999)),
                            child: Text(_breakChip(s), style: ClinicText.small.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.warningText)),
                          ),
                        ],
                      ],
                      if (widget.changed) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(999)),
                          child: Text('Changed', style: ClinicText.small.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.warningText)),
                        ),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OffCircle extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size(64, 64),
        painter: _DashedCirclePainter(),
        child: const SizedBox(width: 64, height: 64, child: Icon(Icons.add_rounded, size: 24, color: AppColors.textSecondary)),
      );
}

class _DashedCirclePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.borderStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final r = size.width / 2 - 1;
    const dashes = 18;
    for (var i = 0; i < dashes; i++) {
      final a = i * 2 * math.pi / dashes;
      canvas.drawArc(Rect.fromCircle(center: size.center(Offset.zero), radius: r), a, math.pi / dashes, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// 12-hour face: 12 hour ticks, a light track and the working time as a green arc.
class _RingPainter extends CustomPainter {
  _RingPainter(this.start, this.end, [this.breaks = const []]);
  final int start, end;
  final List<DayBreak> breaks;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final tick = Paint()
      ..color = AppColors.borderStrong
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * 30, c + Offset(math.cos(a), math.sin(a)) * 31.5, tick);
    }
    final rect = Rect.fromCircle(center: c, radius: 26);
    canvas.drawCircle(c, 26, Paint()..color = AppColors.cream..style = PaintingStyle.stroke..strokeWidth = 7);
    final sweep = (end - start).clamp(0, 720) / 720 * 2 * math.pi;
    canvas.drawArc(
      rect,
      (start % 720) / 720 * 2 * math.pi - math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
    for (final b in breaks) {
      canvas.drawArc(
        rect,
        (b.startMinutes % 720) / 720 * 2 * math.pi - math.pi / 2,
        (b.endMinutes - b.startMinutes) / 720 * 2 * math.pi,
        false,
        Paint()
          ..color = AppColors.warning
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.start != start || old.end != end || old.breaks != breaks;
}

// ------------------------------------------------------------------ off day

class _OffDayDialog extends StatelessWidget {
  const _OffDayDialog({required this.day, required this.schedule, required this.forClinic});
  final String day;
  final Map<String, DaySchedule?> schedule;
  final bool forClinic;

  @override
  Widget build(BuildContext context) {
    // One "Same as ..." button per different set of hours, named after the first day that has it.
    final options = <(String, DaySchedule)>[];
    for (final k in weekdayKeys) {
      final s = schedule[k];
      if (s != null && !options.any((o) => _same(o.$2, s))) options.add((k, s));
    }
    final name = dayNames[day]!;
    return AppDialog(
      title: name,
      width: 400,
      actions: [CancelButton(onPressed: () => Navigator.pop(context))],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(forClinic ? 'The clinic is closed on $name.' : 'Off on $name. Patients can\'t book this day.', style: AppText.bodyMedium.copyWith(color: AppColors.textPrimary)),
        const SizedBox(height: 14),
        Text('${forClinic ? 'Open' : 'Work on'} $name with', style: ClinicText.small.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final o in options.take(3)) ...[
          OutlinedButton(
            onPressed: () => Navigator.pop(context, o.$2),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44), alignment: Alignment.centerLeft),
            child: Text('Same as ${dayNames[o.$1]} · ${Fmt.timeRangeShort(o.$2)}'),
          ),
          const SizedBox(height: 8),
        ],
        FilledButton(onPressed: () => Navigator.pop(context, 'other'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)), child: const Text('Pick other times')),
      ]),
    );
  }
}

// ------------------------------------------------------------------ big clock

class _ClockDialog extends StatefulWidget {
  const _ClockDialog({required this.day, required this.schedule, required this.seed, required this.forClinic});
  final String day;
  final Map<String, DaySchedule?> schedule;
  final DaySchedule seed;
  final bool forClinic;

  @override
  State<_ClockDialog> createState() => _ClockDialogState();
}

class _ClockDialogState extends State<_ClockDialog> {
  late int _start = widget.seed.startMinutes.clamp(_minStart, _maxEnd - _step);
  late int _end = widget.seed.endMinutes.clamp(_minStart + _step, _maxEnd);
  late final int _wasMinutes = widget.schedule[widget.day] == null ? 0 : widget.schedule[widget.day]!.endMinutes - widget.schedule[widget.day]!.startMinutes;
  bool _on = true;

  /// Breaks being edited: kind -> (start, end) in minutes (D-97).
  late final Map<BreakKind, (int, int)> _breaks = {
    for (final b in widget.seed.breaks) b.kind: (b.startMinutes, b.endMinutes),
  };

  /// Which handle is being dragged: 0 start, 1 end.
  int _active = 1;
  final Set<String> _same = {};
  final _startFocus = FocusNode();
  final _endFocus = FocusNode();

  static const double _size = 260;

  @override
  void dispose() {
    _startFocus.dispose();
    _endFocus.dispose();
    super.dispose();
  }

  bool get _hoursValid => !_on || _end > _start;

  /// Same messages as the database check (D-97). Null when the breaks are fine.
  String? get _breakError {
    if (!_on || !_hoursValid) return null;
    final list = _breaks.entries.toList()..sort((a, b) => a.value.$1.compareTo(b.value.$1));
    for (final e in list) {
      final (s, en) = e.value;
      if (en - s < 30) return 'A break must be at least 30 minutes.';
      if (s <= _start || en >= _end) return '${e.key.label} must be inside ${Fmt.time(_hhmm(_start))} – ${Fmt.time(_hhmm(_end))}.';
    }
    for (var i = 0; i + 1 < list.length; i++) {
      if (list[i].value.$2 > list[i + 1].value.$1) {
        return '${list[i].key == BreakKind.lunch ? 'Lunch' : 'Jumma'} overlaps ${list[i + 1].key == BreakKind.lunch ? 'lunch' : 'Jumma'}. Move one of them.';
      }
    }
    return null;
  }

  bool get _valid => _hoursValid && _breakError == null;

  List<DayBreak> _breakList({bool friday = true}) {
    final list = [
      for (final e in _breaks.entries)
        if (friday || e.key != BreakKind.jumma) DayBreak(e.key, _hhmm(e.value.$1), _hhmm(e.value.$2)),
    ]..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return list;
  }

  void _toggleBreak(BreakKind kind, bool on) => setState(() {
        if (!on) {
          _breaks.remove(kind);
          return;
        }
        // Default time: 1 – 2 PM (Jumma) or 2 – 3 PM when Jumma already holds 1 – 2 PM; kept inside the day.
        var s = kind == BreakKind.lunch && _breaks.containsKey(BreakKind.jumma) ? 14 * 60 : 13 * 60;
        if (s <= _start || s + 60 >= _end) s = ((_start + _end) ~/ 2 ~/ _step) * _step - 30;
        _breaks[kind] = (s, s + 60);
      });

  void _setBreak(BreakKind kind, {int? start, int? end}) => setState(() {
        final cur = _breaks[kind]!;
        _breaks[kind] = (start ?? cur.$1, end ?? cur.$2);
      });

  String _hhmm(int m) => minutesToHhmm(m);

  void _done() {
    final value = _on ? DaySchedule(_hhmm(_start), _hhmm(_end), _breakList(friday: widget.day == 'fri')) : null;
    final next = Map<String, DaySchedule?>.of(widget.schedule)..[widget.day] = value;
    if (value != null) {
      for (final k in _same) {
        // Jumma only belongs on Friday.
        next[k] = value.withBreaks(k == 'fri' ? value.breaks : [for (final b in value.breaks) if (b.kind != BreakKind.jumma) b]);
      }
    }
    Navigator.pop(context, next);
  }

  // Angle (clockwise from 12) of a minute on the 12-hour face.
  double _angle(int minutes) => (minutes % 720) / 720 * 2 * math.pi - math.pi / 2;

  Offset _handlePos(int minutes) => const Offset(_size / 2, _size / 2) + Offset(math.cos(_angle(minutes)), math.sin(_angle(minutes))) * (_size / 2 - 26);

  void _pickHandle(Offset p) {
    final ds = (p - _handlePos(_start)).distance, de = (p - _handlePos(_end)).distance;
    setState(() => _active = ds < de ? 0 : 1);
    (_active == 0 ? _startFocus : _endFocus).requestFocus();
  }

  void _drag(Offset p) {
    final v = p - const Offset(_size / 2, _size / 2);
    var a = math.atan2(v.dy, v.dx) + math.pi / 2; // clockwise from 12
    if (a < 0) a += 2 * math.pi;
    var m12 = (a / (2 * math.pi) * 720 / _step).round() * _step; // 0..720
    if (m12 >= 720) m12 = 0;
    final current = _active == 0 ? _start : _end;
    // Passing 12 flips AM / PM on its own: take the nearest of the same clock time in the morning, evening or at midnight.
    var best = m12;
    for (final cand in [m12, m12 + 720, m12 + 1440]) {
      if ((cand - current).abs() < (best - current).abs()) best = cand;
    }
    setState(() {
      if (_active == 0) {
        _start = best.clamp(_minStart, _maxEnd - _step);
      } else {
        _end = best.clamp(_minStart + _step, _maxEnd);
      }
    });
  }

  void _nudge(int which, int delta) => setState(() {
        _active = which;
        if (which == 0) {
          _start = (_start + delta).clamp(_minStart, _maxEnd - _step);
        } else {
          _end = (_end + delta).clamp(_minStart + _step, _maxEnd);
        }
      });

  void _setHalf(int which, bool pm) => setState(() {
        final v = which == 0 ? _start : _end;
        final shifted = pm ? (v % 720) + 720 : v % 720;
        if (which == 0) {
          _start = shifted.clamp(_minStart, _maxEnd - _step);
        } else {
          _end = shifted.clamp(_minStart + _step, _maxEnd);
        }
      });

  Widget _timeBox(String label, int which, int minutes, FocusNode node) {
    final active = _active == which;
    final pm = minutes >= 720;
    return Expanded(
      child: Focus(
        focusNode: node,
        onKeyEvent: (_, e) {
          if (e is KeyUpEvent) return KeyEventResult.ignored;
          if (e.logicalKey == LogicalKeyboardKey.arrowUp || e.logicalKey == LogicalKeyboardKey.arrowRight) {
            _nudge(which, _step);
            return KeyEventResult.handled;
          }
          if (e.logicalKey == LogicalKeyboardKey.arrowDown || e.logicalKey == LogicalKeyboardKey.arrowLeft) {
            _nudge(which, -_step);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (context) => InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() => _active = which);
              node.requestFocus();
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: ClinicColors.quiet,
                border: Border.all(color: active || Focus.of(context).hasFocus ? AppColors.primary : Colors.transparent, width: 2),
              ),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: ClinicText.small.copyWith(fontSize: 11)),
                    Text(Fmt.time(_hhmm(minutes)), style: AppText.labelMedium.copyWith(fontSize: 15, fontWeight: FontWeight.w800)),
                  ]),
                ),
                _AmPm(pm: pm, onChanged: (v) => _setHalf(which, v)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final minutes = _end - _start;
    final changed = _valid && _on && _wasMinutes > 0 && minutes != _wasMinutes;
    final name = dayNames[widget.day]!;
    return AppDialog(
      title: name,
      width: 420,
      actions: [
        CancelButton(onPressed: () => Navigator.pop(context)),
        FilledButton(onPressed: _valid ? _done : null, child: const Text('Done')),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(_on ? (widget.forClinic ? 'Open this day' : 'Working this day') : (widget.forClinic ? 'Closed' : 'Day off'), style: AppText.labelMedium)),
          Switch(value: _on, onChanged: (v) => setState(() => _on = v)),
        ]),
        if (_on) ...[
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: _size,
              height: _size,
              child: GestureDetector(
                onPanDown: (d) => _pickHandle(d.localPosition),
                onPanUpdate: (d) => _drag(d.localPosition),
                child: Stack(alignment: Alignment.center, children: [
                  CustomPaint(size: const Size(_size, _size), painter: _BigClockPainter(_start, _end, _hoursValid, [for (final e in _breaks.entries) e.value])),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_valid ? _hoursLong(minutes) : '—', style: AppText.titleLarge.copyWith(fontSize: 30, fontWeight: FontWeight.w800, color: _valid ? AppColors.primary : AppColors.danger)),
                    if (changed) Text('was ${_hoursLong(_wasMinutes)}', style: ClinicText.small),
                  ]),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [_timeBox('Starts', 0, _start, _startFocus), const SizedBox(width: 10), _timeBox('Ends', 1, _end, _endFocus)]),
          if (!_hoursValid) ...[const SizedBox(height: 10), const NoteBox.error('End time must be after start time, on the same day.')],
          if (_hoursValid) ...[
            const SizedBox(height: 14),
            Text('Breaks', style: ClinicText.small.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (widget.day == 'fri') _BreakRow(kind: BreakKind.jumma, value: _breaks[BreakKind.jumma], lo: _start, hi: _end, onToggle: (v) => _toggleBreak(BreakKind.jumma, v), onChange: (s, e) => _setBreak(BreakKind.jumma, start: s, end: e)),
            _BreakRow(kind: BreakKind.lunch, value: _breaks[BreakKind.lunch], lo: _start, hi: _end, onToggle: (v) => _toggleBreak(BreakKind.lunch, v), onChange: (s, e) => _setBreak(BreakKind.lunch, start: s, end: e)),
            if (_breakError != null) ...[const SizedBox(height: 6), NoteBox.error(_breakError!)],
          ],
          const SizedBox(height: 14),
          Text('Same hours on', style: ClinicText.small.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final k in weekdayKeys)
              _DayDot(
                letter: dayNames[k]![0],
                label: dayNames[k]!,
                selected: k == widget.day || _same.contains(k),
                locked: k == widget.day,
                onTap: () => setState(() => _same.contains(k) ? _same.remove(k) : _same.add(k)),
              ),
          ]),
        ] else ...[
          const SizedBox(height: 8),
          Text(widget.forClinic ? 'The clinic is closed on $name.' : 'Patients can\'t book $name.', style: ClinicText.small),
        ],
      ]),
    );
  }
}

/// One break line: a tick box and, when ticked, two time pickers in 30-minute steps.
class _BreakRow extends StatelessWidget {
  const _BreakRow({required this.kind, required this.value, required this.lo, required this.hi, required this.onToggle, required this.onChange});
  final BreakKind kind;
  final (int, int)? value;
  final int lo, hi;
  final ValueChanged<bool> onToggle;
  final void Function(int? start, int? end) onChange;

  @override
  Widget build(BuildContext context) {
    final on = value != null;
    DropdownButton<int> picker(String label, int current, ValueChanged<int> set) {
      final items = <int>{for (var m = lo; m <= hi; m += _step) m, current}.toList()..sort();
      return DropdownButton<int>(
        value: current,
        isDense: true,
        underline: const SizedBox.shrink(),
        items: [for (final m in items) DropdownMenuItem(value: m, child: Text(Fmt.time(minutesToHhmm(m)), semanticsLabel: '$label ${Fmt.time(minutesToHhmm(m))}'))],
        onChanged: (v) => v == null ? null : set(v),
      );
    }

    return Row(children: [
      Checkbox(value: on, onChanged: (v) => onToggle(v ?? false), visualDensity: VisualDensity.compact),
      Expanded(child: Text(kind == BreakKind.jumma ? 'Jumma break' : 'Lunch break', style: AppText.bodyMedium)),
      if (on) ...[
        picker('Break starts', value!.$1, (v) => onChange(v, null)),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('to')),
        picker('Break ends', value!.$2, (v) => onChange(null, v)),
      ],
    ]);
  }
}

class _AmPm extends StatelessWidget {
  const _AmPm({required this.pm, required this.onChanged});
  final bool pm;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String t, bool on, bool value) => InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(value),
          child: Container(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: Text(t, style: ClinicText.small.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: on ? AppColors.onPrimary : AppColors.textSecondary)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [seg('AM', !pm, false), seg('PM', pm, true)]),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.letter, required this.label, required this.selected, required this.locked, required this.onTap});
  final String letter, label;
  final bool selected, locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: 'Same hours on $label',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: locked ? null : onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? AppColors.primary : ClinicColors.quiet,
              border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: 1.5),
            ),
            child: Text(letter, style: AppText.labelMedium.copyWith(fontWeight: FontWeight.w800, color: selected ? AppColors.onPrimary : AppColors.textPrimary)),
          ),
        ),
      );
}

class _BigClockPainter extends CustomPainter {
  _BigClockPainter(this.start, this.end, this.valid, [this.breaks = const []]);
  final int start, end;
  final bool valid;
  final List<(int, int)> breaks;

  double _a(int m) => (m % 720) / 720 * 2 * math.pi - math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 26;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r + 20), c + Offset(math.cos(a), math.sin(a)) * (r + 24), Paint()..color = AppColors.borderStrong..strokeWidth = 2..strokeCap = StrokeCap.round);
    }
    // Face numbers 12, 3, 6, 9.
    for (final (n, ang) in [(12, -math.pi / 2), (3, 0.0), (6, math.pi / 2), (9, math.pi)]) {
      final tp = TextPainter(text: TextSpan(text: '$n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textMuted)), textDirection: TextDirection.ltr)..layout();
      final o = c + Offset(math.cos(ang), math.sin(ang)) * (r - 26);
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }
    canvas.drawCircle(c, r, Paint()..color = AppColors.cream..style = PaintingStyle.stroke..strokeWidth = 16);
    final sweep = (end - start).clamp(0, 720) / 720 * 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      _a(start),
      sweep,
      false,
      Paint()
        ..color = valid ? AppColors.primary : AppColors.danger
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round,
    );
    for (final (bs, be) in breaks) {
      if (be <= bs) continue;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        _a(bs),
        (be - bs).clamp(0, 720) / 720 * 2 * math.pi,
        false,
        Paint()
          ..color = AppColors.warning
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16,
      );
    }
    void handle(int m, String letter, Color bg) {
      final o = c + Offset(math.cos(_a(m)), math.sin(_a(m))) * r;
      canvas.drawCircle(o, 15, Paint()..color = const Color(0x33000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(o, 14, Paint()..color = AppColors.cream);
      canvas.drawCircle(o, 14, Paint()..color = bg..style = PaintingStyle.stroke..strokeWidth = 2);
      final tp = TextPainter(text: TextSpan(text: letter, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: bg)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }

    handle(start, 'S', AppColors.primary);
    handle(end, 'E', valid ? AppColors.primary : AppColors.danger);
  }

  @override
  bool shouldRepaint(covariant _BigClockPainter old) => old.start != start || old.end != end || old.valid != valid || old.breaks.toString() != breaks.toString();
}

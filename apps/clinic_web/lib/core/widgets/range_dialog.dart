import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'clinic_kit.dart';

/// Pick a range of days (D-89): quick choices on top (Today, Last 7 days, Last 30 days, This month, Last
/// month), then a month calendar. Tap a first day, then a last day. Replaces the plain system picker.
/// Returns null when closed without choosing.
Future<DateTimeRange?> showRangeDialog(
  BuildContext context, {
  required DateTime first,
  required DateTime last,
  required DateTimeRange initial,
  String title = 'Pick dates',
  String confirmLabel = 'Use these dates',
}) =>
    showDialog<DateTimeRange>(
      context: context,
      builder: (_) => _RangeDialog(first: first, last: last, initial: initial, title: title, confirmLabel: confirmLabel),
    );

class _RangeDialog extends StatefulWidget {
  const _RangeDialog({required this.first, required this.last, required this.initial, required this.title, required this.confirmLabel});
  final DateTime first;
  final DateTime last;
  final DateTimeRange initial;
  final String title;
  final String confirmLabel;

  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}

class _RangeDialogState extends State<_RangeDialog> {
  late DateTime _start = DateUtils.dateOnly(widget.initial.start);

  /// Null while only the first day of a new range is chosen.
  late DateTime? _end = DateUtils.dateOnly(widget.initial.end);
  late DateTime _month = DateTime(widget.initial.end.year, widget.initial.end.month);

  DateTime get _first => DateUtils.dateOnly(widget.first);
  DateTime get _last => DateUtils.dateOnly(widget.last);

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  void _choose(DateTime day) => setState(() {
        if (_end != null) {
          // A new range starts.
          _start = day;
          _end = null;
        } else if (day.isBefore(_start)) {
          _end = _start;
          _start = day;
        } else {
          _end = day;
        }
      });

  void _preset(DateTime start, DateTime end) => setState(() {
        _start = start.isBefore(_first) ? _first : start;
        _end = end.isAfter(_last) ? _last : end;
        _month = DateTime(_end!.year, _end!.month);
      });

  String _days() {
    final end = _end ?? _start;
    final n = end.difference(_start).inDays + 1;
    return '$n ${n == 1 ? 'day' : 'days'}';
  }

  @override
  Widget build(BuildContext context) {
    final end = _end ?? _start;
    final today = _last;
    final fmt = DateFormat('d MMM');
    final summary = _end == null ? '${fmt.format(_start)} · pick the last day' : (_same(_start, end) ? DateFormat('EEE d MMM y').format(_start) : '${fmt.format(_start)} – ${fmt.format(end)}');
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 18, 12, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF00221F), AppColors.primary]),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.title.toUpperCase(), style: ClinicText.caps.copyWith(fontSize: 10.5, color: AppColors.primarySoft)),
                  const SizedBox(height: 4),
                  Text(summary, style: AppText.titleLarge.copyWith(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.onPrimary)),
                  if (_end != null) Text(_days(), style: AppText.bodyMedium.copyWith(color: AppColors.onPrimaryMuted)),
                ]),
              ),
              IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: AppColors.onPrimary)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _chip('Today', () => _preset(today, today), selected: _end != null && _same(_start, today) && _same(_end!, today)),
                  _chip('Last 7 days', () => _preset(today.subtract(const Duration(days: 6)), today),
                      selected: _end != null && _same(_end!, today) && _end!.difference(_start).inDays == 6),
                  _chip('Last 30 days', () => _preset(today.subtract(const Duration(days: 29)), today),
                      selected: _end != null && _same(_end!, today) && _end!.difference(_start).inDays == 29),
                  _chip('This month', () => _preset(DateTime(today.year, today.month), today),
                      selected: _end != null && _same(_start, DateTime(today.year, today.month)) && _same(_end!, today)),
                  _chip('Last month', () => _preset(DateTime(today.year, today.month - 1), DateTime(today.year, today.month, 0)),
                      selected: _end != null && _same(_start, DateTime(today.year, today.month - 1)) && _same(_end!, DateTime(today.year, today.month, 0))),
                ]),
                const SizedBox(height: 14),
                _monthBar(),
                const SizedBox(height: 6),
                _grid(),
              ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.cream))),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              CancelButton(outlined: true, onPressed: () => Navigator.pop(context)),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _end == null ? null : () => Navigator.pop(context, DateTimeRange(start: _start, end: _end!)),
                child: Text(widget.confirmLabel),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _chip(String label, VoidCallback onTap, {required bool selected}) => FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.cream,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: AppText.labelMedium.copyWith(fontWeight: FontWeight.w600, color: selected ? AppColors.onPrimary : LightColors.textPrimary),
      );

  Widget _monthBar() {
    final canBack = DateTime(_month.year, _month.month).isAfter(DateTime(_first.year, _first.month));
    final canNext = DateTime(_month.year, _month.month + 1).isBefore(DateTime(_last.year, _last.month + 1));
    Widget arrow(IconData icon, String label, VoidCallback? onTap) => IconButton(
          tooltip: label,
          onPressed: onTap,
          style: IconButton.styleFrom(backgroundColor: AppColors.cream, minimumSize: const Size(40, 40)),
          icon: Icon(icon, size: 22),
        );
    return Row(children: [
      arrow(Icons.chevron_left_rounded, 'Previous month', canBack ? () => setState(() => _month = DateTime(_month.year, _month.month - 1)) : null),
      Expanded(
        child: Center(child: Text(DateFormat('MMMM y').format(_month), style: AppText.titleMedium.copyWith(fontWeight: FontWeight.w800))),
      ),
      arrow(Icons.chevron_right_rounded, 'Next month', canNext ? () => setState(() => _month = DateTime(_month.year, _month.month + 1)) : null),
    ]);
  }

  Widget _grid() {
    final firstOfMonth = DateTime(_month.year, _month.month);
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final lead = firstOfMonth.weekday - 1; // Monday first
    final rows = ((lead + days) / 7).ceil();
    final end = _end ?? _start;
    const names = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

    Widget cell(int index) {
      final no = index - lead + 1;
      if (no < 1 || no > days) return const SizedBox.shrink();
      final d = DateTime(_month.year, _month.month, no);
      final enabled = !d.isBefore(_first) && !d.isAfter(_last);
      final isStart = _same(d, _start);
      final isEnd = _same(d, end);
      final inside = !d.isBefore(_start) && !d.isAfter(end);
      final isToday = _same(d, _last);
      final edge = isStart || isEnd;
      // The tint runs behind the days of the range and is rounded at its two ends.
      final tint = inside && !(isStart && isEnd);
      final left = isStart || d.weekday == 1 || no == 1;
      final right = isEnd || d.weekday == 7 || no == days;
      return Semantics(
        button: enabled,
        selected: edge,
        enabled: enabled,
        label: DateFormat('EEEE d MMMM').format(d) + (isToday ? ', today' : ''),
        excludeSemantics: true,
        onTap: enabled ? () => _choose(d) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => _choose(d) : null,
          child: Stack(alignment: Alignment.center, children: [
            if (tint)
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ClinicColors.tint,
                      borderRadius: BorderRadius.horizontal(left: Radius.circular(left ? 20 : 0), right: Radius.circular(right ? 20 : 0)),
                    ),
                  ),
                ),
              ),
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: edge ? AppColors.primary : null,
                shape: BoxShape.circle,
                border: !edge && isToday ? Border.all(color: AppColors.primary, width: 2) : null,
              ),
              child: Text('$no',
                  style: AppText.labelMedium.copyWith(
                    fontSize: 14,
                    fontWeight: edge || isToday ? FontWeight.w800 : FontWeight.w500,
                    color: edge ? AppColors.onPrimary : (enabled ? LightColors.textPrimary : const Color(0xFFC9C2B0)),
                  )),
            ),
          ]),
        ),
      );
    }

    return Column(children: [
      Row(children: [
        for (final (i, n) in names.indexed)
          Expanded(
            child: Center(
              child: Text(n, style: AppText.labelSmall.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: i == 6 ? const Color(0xFFB45309) : const Color(0xFF9AA39F))),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      for (var r = 0; r < rows; r++)
        SizedBox(
          height: math.max(44, 44),
          child: Row(children: [for (var col = 0; col < 7; col++) Expanded(child: cell(r * 7 + col))]),
        ),
    ]);
  }
}

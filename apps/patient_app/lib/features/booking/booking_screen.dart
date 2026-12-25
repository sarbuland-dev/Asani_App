import 'dart:async';
import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/config/env.dart';
import '../../core/errors/app_exception.dart';
import '../../core/net/connectivity.dart';
import 'package:asani_ui/asani_ui.dart';
import '../../data/providers.dart';
import '../family/person_fields.dart' show patientSubtitle;
import '../../core/widgets/dead_end.dart';
import '../token/cream_slip.dart';
import '../token/slip_actions.dart';
import '../token/slip_card.dart';
import 'booking_line.dart';
import '../../core/router/line_page.dart';

/// S-08 → S-09 → S-10 on one page (PRD F-04, board P4, D-109): one line runs down through the three steps, and on
/// Confirm booking it goes on to the token slip, where the number rolls in. There is no separate "Token booked" page.
class BookingScreen extends ConsumerStatefulWidget {
  const BookingScreen({super.key, required this.clinicId, required this.doctorId, this.initialPatientId, this.initialDate});
  final String clinicId;
  final String doctorId;
  final String? initialPatientId;
  final String? initialDate;

  @override
  ConsumerState<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends ConsumerState<BookingScreen> with TickerProviderStateMixin {
  int _step = 0;
  String? _patientId;
  String? _date;

  /// True while [_date] was chosen by the app, not by the patient.
  bool _autoDate = false;

  /// D-50: which month of the booking window the calendar shows (‹ › arrows).
  int _monthIdx = 0;
  bool _booking = false;

  /// The booked token. Set once the line has reached the slip and the number has rolled in.
  Token? _booked;
  String? _rolling;

  /// True while the slip stands below the steps (from Confirm booking on).
  bool _slip = false;

  late final _tip = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  late final _go = AnimationController(vsync: this, duration: const Duration(milliseconds: 1350));
  late final _tick = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  final _scroll = ScrollController();
  final _spots = BookingSpots();
  String? _error;
  bool _prefilled = false;
  bool _opened = false;

  bool get _calm => Motion.reduced(context);

  /// Active token of [patientId] with this doctor on [date], if any (BR-5).
  Token? _existingToken(List<Token> tokens, String patientId, String date) => tokens
      .where((t) => t.patientId == patientId && t.doctorId == widget.doctorId && t.date == date && t.status.isActive)
      .firstOrNull;

  void _applyPrefill(Doctor doctor, List<Patient> patients) {
    if (_prefilled) return;
    _prefilled = true;
    final asked = widget.initialPatientId ?? ref.read(bookingForProvider);
    if (asked != null && patients.any((p) => p.id == asked)) {
      _patientId = asked;
      _step = 1;
      final d = widget.initialDate;
      if (d != null) {
        final now = pktNow();
        final ok = availabilityFor(doctor: doctor, date: parseDayKey(d), now: now).canBook && d.compareTo(dayKey(now)) >= 0;
        if (ok) {
          _date = d;
          _step = 2; // follow-up: user only confirms (PRD F-09)
        }
      }
    } else if (patients.isNotEmpty) {
      _patientId = patients.first.id;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    _calm ? _tip.value = 1 : _run(_tip);
  }

  void _run(AnimationController c) => unawaited(c.forward(from: 0).orCancel.catchError((_) {}));

  /// Another person or date in the same step: the line slides to it.
  void _pick(VoidCallback change) {
    _spots.leave(sameStep: true);
    setState(change);
    _calm ? _tip.value = 1 : _run(_tip);
  }

  void _toStep(int step, {VoidCallback? change}) {
    if (_booking || _booked != null) return;
    _spots.leave(sameStep: false, flyFrom: step > _step ? _step : null);
    setState(() {
      _step = step;
      _error = null;
      change?.call();
    });
    if (_scroll.hasClients && _scroll.offset > 0) {
      _calm ? _scroll.jumpTo(0) : unawaited(_scroll.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeInOutCubic));
    }
    _calm ? _tip.value = 1 : _run(_tip);
  }

  void _back() {
    if (_booked != null) return context.go('/home');
    if (_booking) return;
    _step > 0 ? _toStep(_step - 1) : context.pop();
  }

  Future<void> _confirm(Doctor doctor) async {
    if (_booking || _patientId == null || _date == null) return;
    // S-17 primer, once, before the first booking.
    final settings = ref.read(settingsRepositoryProvider).settings;
    if (!settings.primerShown) {
      await context.push('/notifications');
      if (!mounted) return;
    }
    setState(() {
      _booking = true;
      _slip = true;
      _error = null;
    });
    // The line and the page go down to the slip while the server works; it waits there if the internet is slow.
    final there = _travel();
    try {
      final token = await ref.read(tokenRepositoryProvider).bookToken(
            clinicId: widget.clinicId,
            doctorId: widget.doctorId,
            patientId: _patientId!,
            date: _date!,
          );
      await there;
      if (!mounted) return;
      if (!_calm) {
        // The digits roll before the real number, which only the server gives, stands still.
        final rnd = math.Random();
        for (var i = 0; i < 14; i++) {
          setState(() => _rolling = '${10 + rnd.nextInt(89)}');
          await Future<void>.delayed(const Duration(milliseconds: 50));
          if (!mounted) return;
        }
      }
      setState(() {
        _booked = token;
        _booking = false;
      });
      _calm ? _tick.value = 1 : _run(_tick);
    } catch (e) {
      await there;
      if (!mounted) return;
      if (!_calm) {
        unawaited(_go.reverse().orCancel.catchError((_) {}));
        await _scroll.animateTo(0, duration: const Duration(milliseconds: 700), curve: Curves.easeInOutCubic);
        if (!mounted) return;
      }
      _go.value = 0;
      setState(() {
        _error = AppException.messageOf(e);
        _booking = false;
        _slip = false;
        _rolling = null;
      });
    }
  }

  Future<void> _travel() async {
    await WidgetsBinding.instance.endOfFrame; // the slip is laid out first
    if (!mounted) return;
    final to = math.min(_scroll.position.maxScrollExtent, math.max(0.0, (_spots.slipTop ?? 0) - 175));
    if (_calm) {
      _go.value = 1;
      _scroll.jumpTo(to);
      return;
    }
    _run(_go);
    await _scroll.animateTo(to, duration: const Duration(milliseconds: 1350), curve: Curves.easeInOutCubic);
  }

  @override
  void dispose() {
    _tip.dispose();
    _go.dispose();
    _tick.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doctorAsync = ref.watch(doctorProvider(widget.doctorId));
    final clinicAsync = ref.watch(clinicProvider(widget.clinicId));
    final doctor = doctorAsync.value;
    final clinic = clinicAsync.value;
    final patientsAsync = ref.watch(myPatientsProvider);
    final tokens = ref.watch(myTokensProvider).value ?? const <Token>[];

    if (doctor == null || clinic == null || !patientsAsync.hasValue) {
      void retry() {
        ref.invalidate(doctorProvider(widget.doctorId));
        ref.invalidate(clinicProvider(widget.clinicId));
        ref.invalidate(myPatientsProvider);
      }

      final failed = [doctorAsync, clinicAsync, patientsAsync].where((a) => a.hasError && !a.hasValue).firstOrNull;
      if (failed != null) {
        return LoadErrorScreen(error: failed.error, onRetry: retry);
      }
      if ((doctorAsync.hasValue && doctor == null) || (clinicAsync.hasValue && clinic == null)) {
        return const NotFoundScreen(
          icon: Icons.medical_services_outlined,
          title: 'Doctor not found',
          message: 'This doctor is no longer listed at this clinic.',
        );
      }
      return LoadingScreen(onRetry: retry, onBack: () => leavePage(context));
    }
    final patients = patientsAsync.value!;
    _applyPrefill(doctor, patients);
    // "Book again" and alert links open on the date step: pick the first open day there too (B14).
    if (_step == 1 && _date == null) {
      _date = _firstBookableDate(doctor);
      _autoDate = _date != null;
    }

    final patient = patients.where((p) => p.id == _patientId).firstOrNull;
    final today = dayKey(pktNow());
    final blockedToday = patient == null ? null : _existingToken(tokens, patient.id, today);
    final done = _booked;
    final blockedOnDate = (patient == null || _date == null || _booking || done != null) ? null : _existingToken(tokens, patient.id, _date!);

    // Booking needs internet (ARCHITECTURE.md §8); the demo works without it.
    final online = Env.isDemo || ref.watch(isOnlineProvider);
    final canContinue = switch (_step) {
      0 => patient != null && !(blockedToday != null && _isOnlyToday(doctor)),
      1 => _date != null && blockedOnDate == null,
      _ => !_booking && blockedOnDate == null && online,
    };
    final schedule = _date == null ? null : doctor.scheduleOn(parseDayKey(_date!));
    final titles = [
      _step > 0 && patient != null ? patient.name : 'Who is the patient?',
      _step > 1 && _date != null
          ? '${Fmt.shortDay(_date!)}${schedule == null ? '' : ' · ${Fmt.timeRangeShort(schedule)}'}'
          : 'Pick a date',
      'Confirm',
    ];
    final error = _error ??
        (_step > 0 && blockedOnDate != null && patient != null
            ? '${patient.name} already has token ${blockedOnDate.label} with this doctor on this day.'
            : null);

    return PopScope(
      canPop: _step == 0 && !_booking && done == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: StatusBarScrim(
        child: Scaffold(
          backgroundColor: AppColors.page,
          // The header is painted last: the line comes out from under it.
          body: Column(
            verticalDirection: VerticalDirection.up,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                        controller: _scroll,
                        // The page moves by itself while the line travels.
                        physics: _booking ? const NeverScrollableScrollPhysics() : null,
                        child: LineEnd(shape: LineShape.point, at: const Offset(44, 0), way: const [320, 560, 180, 360, 44], child: BookingLine(
                          spots: _spots,
                          tip: _tip,
                          go: _go,
                          tick: _tick,
                          step: _step,
                          pick: _step == 0 ? 'p$_patientId' : (_step == 1 && _date != null ? 'd$_date' : null),
                          flyText: _step == 0 ? '' : titles[_step - 1],
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: box.maxHeight),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              const SizedBox(height: 28),
                              IgnorePointer(
                                ignoring: _booking || done != null,
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  for (var i = 0; i < 3; i++) ...[
                                    _title(i, titles[i]),
                                    StepBody(
                                      open: _step == i,
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(76, 6, 24, 12),
                                        child: switch (i) {
                                          0 => _patientStep(patients, tokens, doctor),
                                          1 => _dateStep(doctor),
                                          _ => _date == null ? const SizedBox.shrink() : _confirmStep(clinic, doctor),
                                        },
                                      ),
                                    ),
                                  ],
                                ]),
                              ),
                              if (_slip && patient != null) ...[
                                const SizedBox(height: 190),
                                Padding(
                                  key: _spots.slip,
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: _slipCard(clinic, doctor, patient),
                                ),
                                // Room below, so the page can bring the slip up under the header.
                                SizedBox(height: math.max(24, box.maxHeight - 175 - 322)),
                              ],
                            ]),
                          ),
                        )),
                      ),
                    ),
                  ),
                  if (error != null)
                    Padding(padding: const EdgeInsets.fromLTRB(20, Gap.sm, 20, 0), child: Semantics(liveRegion: true, child: _ErrorBox(text: error))),
                  _buttons(clinic, doctor, online, canContinue),
                ]),
              ),
              Container(
                decoration: AppColors.headerBox(32),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, Gap.sm, 20, 20),
                    child: Row(children: [
                      HeaderBackButton(onPressed: _back, icon: done == null ? Icons.chevron_left_rounded : Icons.close_rounded),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(done == null ? 'Book a token' : 'Token booked',
                              style: AppText.titleMedium.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700)),
                          Text(done == null ? '${doctor.name} · ${clinic.name}' : 'Show this slip at reception',
                              style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                      if (done != null)
                        Semantics(
                          button: true,
                          label: 'Save slip',
                          excludeSemantics: true,
                          onTap: () => saveSlip(context, ref, SlipCard.live(done, doctor, clinic)),
                          child: Material(
                            color: AppColors.headerChip,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => saveSlip(context, ref, SlipCard.live(done, doctor, clinic)),
                              child: const SizedBox.square(dimension: 48, child: Icon(Icons.download_rounded, color: AppColors.onPrimary, size: 20)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One step's title beside its circle on the line. A finished step shows what was picked and opens again on a tap.
  Widget _title(int i, String text) {
    final closed = i < _step;
    final row = SizedBox(
      key: _spots.titles[i],
      height: 56,
      child: Padding(
        padding: const EdgeInsets.only(left: 78, right: 24),
        child: Row(children: [
          Expanded(
            child: AnimatedBuilder(
              animation: _tip,
              // The picked name or date is flying to this place: it stands here once it has landed.
              builder: (context, child) => Opacity(opacity: _spots.flying(i, _tip.value) ? 0 : 1, child: child),
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.titleMedium.copyWith(
                      fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: i > _step ? AppColors.textSecondary : AppColors.textPrimary)),
            ),
          ),
          if (closed) Text('Change', style: AppText.labelMedium.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
    return Semantics(
      container: true,
      button: closed,
      header: !closed,
      label: closed ? 'Step ${i + 1} of 3, $text. Change' : 'Step ${i + 1} of 3, $text',
      excludeSemantics: true,
      onTap: closed ? () => _toStep(i) : null,
      child: closed ? InkWell(onTap: () => _toStep(i), child: row) : row,
    );
  }

  Widget _slipCard(Clinic clinic, Doctor doctor, Patient patient) {
    final token = _booked ??
        Token(
          id: '',
          clinicId: clinic.id,
          doctorId: doctor.id,
          date: _date!,
          number: 0,
          tokenPrefix: doctor.tokenPrefix,
          patientId: patient.id,
          patientSnapshot: PatientSnapshot(
              name: patient.name, birthYear: patient.birthYear, gender: patient.gender, relation: patient.relation, phone: patient.phone),
          bookedByUserId: null,
          createdAt: DateTime.now(),
        );
    final day = ref.watch(queueDayProvider((doctorId: doctor.id, date: token.date))).value;
    final chip = token.date != dayKey(pktNow())
        ? (Fmt.shortDay(token.date), AppColors.surface, AppColors.accent)
        : switch (day?.sessionStatus) {
            SessionStatus.running => ('● Live', AppColors.fill, AppColors.onFill),
            SessionStatus.paused => ('Paused', AppColors.warningContainer, AppColors.warningText),
            SessionStatus.ended => ('Session ended', AppColors.raised, AppColors.textSecondary),
            _ => ('Not started', AppColors.warningContainer, AppColors.warningText),
          };
    return CreamSlip(token: token, clinic: clinic, doctor: doctor, chip: chip, pending: _booked == null, rolling: _rolling);
  }

  Widget _buttons(Clinic clinic, Doctor doctor, bool online, bool canContinue) {
    final done = _booked;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, Gap.lg),
        // The button splits in two once the token is booked.
        child: LayoutBuilder(
          builder: (context, box) => Row(children: [
            AnimatedContainer(
              duration: _calm ? Duration.zero : const Duration(milliseconds: 500),
              curve: Curves.easeInOutCubic,
              width: done == null ? 0 : box.maxWidth * 0.45,
              height: 54,
              clipBehavior: Clip.hardEdge,
              decoration: const BoxDecoration(),
              child: done == null
                  ? null
                  : OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: box.maxWidth * 0.45,
                      maxWidth: box.maxWidth * 0.45,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), side: BorderSide(color: AppColors.accent, width: 2)),
                          onPressed: () => shareSlip(context, ref, SlipCard.live(done, doctor, clinic)),
                          child: const Text('Share slip'),
                        ),
                      ),
                    ),
            ),
            Expanded(
              child: FilledButton(
                onPressed: done != null
                    ? () => context.pushReplacement('/token/${done.id}')
                    // Stays in its colours while it works; it just cannot be pressed again.
                    : _booking
                        ? () {}
                        : canContinue
                            ? () {
                                if (_step == 0) {
                                  _toStep(1, change: () {
                                    if (_date == null) {
                                      _date = _firstBookableDate(doctor);
                                      _autoDate = true;
                                    }
                                  });
                                } else if (_step == 1) {
                                  _toStep(2);
                                } else {
                                  unawaited(_confirm(doctor));
                                }
                              }
                            : null,
                child: done != null
                    ? const Text('Track token')
                    : _booking
                        ? const BusyLabel('Booking…')
                        : Text(_step == 2 ? (online ? 'Confirm booking' : 'Needs internet') : 'Continue'),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// When today is the only bookable day, a patient with a token today can't continue.
  bool _isOnlyToday(Doctor doctor) => doctor.bookingWindowDays <= 1;

  String? _firstBookableDate(Doctor doctor) {
    final now = pktNow();
    for (final d in bookingDates(doctor, now)) {
      final key = dayKey(d);
      final day = ref.read(queueDayProvider((doctorId: doctor.id, date: key))).value;
      if (availabilityFor(doctor: doctor, date: d, day: day, now: now).canBook) return key;
    }
    return null;
  }

  // ---------------------------------------------------------------- step 1

  /// Board P4 S-08: one card per family member; the line bends into the chosen, filled one. Someone who already has a
  /// token today has an amber note.
  Widget _patientStep(List<Patient> patients, List<Token> tokens, Doctor doctor) {
    final today = dayKey(pktNow());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in patients)
        Builder(builder: (context) {
          final existing = _existingToken(tokens, p.id, today);
          final selected = p.id == _patientId;
          final blocked = existing != null && _isOnlyToday(doctor);
          final onTap = blocked || selected ? null : () => _pick(() => _patientId = p.id);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              button: true,
              selected: selected,
              label: '${p.name}, ${patientSubtitle(p)}${existing == null ? '' : '. Already has token ${existing.label} today'}',
              excludeSemantics: true,
              // Picked already: a press keeps it picked.
              onTap: selected && !blocked ? () {} : onTap,
              child: Opacity(
                opacity: blocked ? 0.6 : 1,
                child: PressScale(
                  enabled: onTap != null,
                  child: AnimatedContainer(
                    key: _spots.of('p${p.id}'),
                    duration: _calm ? Duration.zero : const Duration(milliseconds: 300),
                    constraints: const BoxConstraints(minHeight: 68),
                    decoration: BoxDecoration(color: selected ? AppColors.fill : AppColors.raised, borderRadius: BorderRadius.circular(18)),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: onTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.labelLarge.copyWith(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: selected ? AppColors.onFill : (existing != null ? AppColors.textSecondary : AppColors.textPrimary))),
                            Text(
                              existing == null ? patientSubtitle(p) : 'Already has token ${existing.label} today',
                              style: AppText.labelSmall.copyWith(
                                  fontSize: 13,
                                  color: selected
                                      ? AppColors.onFillMuted
                                      : (existing == null ? AppColors.textSecondary : AppColors.warningText),
                                  fontWeight: existing == null ? FontWeight.w500 : FontWeight.w600),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      // Same action as the Family tab.
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20)),
          onPressed: () async {
            final p = await context.push<Patient>('/family/new?from=booking');
            if (p != null && mounted) _pick(() => _patientId = p.id);
          },
          child: Text('+ Add family member', style: AppText.labelLarge.copyWith(fontSize: 15, color: AppColors.accent, fontWeight: FontWeight.w700)),
        ),
      ),
    ]);
  }

  // ---------------------------------------------------------------- step 2

  /// Board P4 S-09: a calendar of the booking window (a small bar under each day shows how full it is, amber = full,
  /// an amber dot = on leave, a stroke = no clinic), then the card of the chosen day's session.
  Widget _dateStep(Doctor doctor) {
    final now = pktNow();
    final dates = bookingDates(doctor, now);
    final inWindow = {for (final d in dates) dayKey(d)};
    final first = dateOnly(now).subtract(Duration(days: now.weekday - 1));
    final last = dates.isEmpty ? first : dates.last.add(Duration(days: 7 - dates.last.weekday));
    final allDays = [for (var d = first; !d.isAfter(last); d = d.add(const Duration(days: 1))) d];
    // D-50: one month at a time, with ‹ › when the window crosses into the next month.
    final months = <DateTime>{for (final d in dates.isEmpty ? [dateOnly(now)] : dates) DateTime(d.year, d.month)}.toList();
    final monthIdx = _monthIdx.clamp(0, months.length - 1);
    final month = months[monthIdx];
    bool inMonth(DateTime d) => d.year == month.year && d.month == month.month;
    // Whole weeks that touch this month; days of other months stay blank.
    final days = <DateTime?>[
      for (var w = 0; w < allDays.length; w += 7)
        if (allDays.skip(w).take(7).any(inMonth))
          for (final d in allDays.skip(w).take(7)) inMonth(d) ? d : null,
    ];

    final selectedDate = _date == null ? null : parseDayKey(_date!);
    final selectedDay = _date == null ? null : ref.watch(queueDayProvider((doctorId: doctor.id, date: _date!))).value;
    final schedule = selectedDate == null ? null : doctor.scheduleOn(selectedDate);
    final booked = selectedDay?.bookedCount ?? 0;
    final isToday = _date == dayKey(now);

    // The app picked this day before its queue had loaded; if it is full, pick again.
    if (_autoDate && selectedDate != null && selectedDay != null &&
        !availabilityFor(doctor: doctor, date: selectedDate, day: selectedDay, now: now).canBook) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_autoDate) return;
        final next = _firstBookableDate(doctor);
        if (next != _date) setState(() => _date = next);
      });
    }

    Widget arrow(IconData icon, String tip, VoidCallback? onTap) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: AppColors.raised, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: onTap == null ? AppColors.textMuted : AppColors.textPrimary),
          ),
        );

    Widget cell(DateTime d) {
      final key = dayKey(d);
      final open = inWindow.contains(key);
      final day = open ? ref.watch(queueDayProvider((doctorId: doctor.id, date: key))).value : null;
      final av = open ? availabilityFor(doctor: doctor, date: d, day: day, now: now) : null;
      final selected = key == _date;
      final canBook = av?.canBook ?? false;
      final full = av == DoctorAvailability.full;
      final fill = full ? 1.0 : (doctor.maxTokensPerDay == 0 ? 0.0 : ((day?.bookedCount ?? 0) / doctor.maxTokensPerDay).clamp(0.0, 1.0));
      final onTap = canBook
          ? () => _pick(() {
                _autoDate = false;
                _date = key;
              })
          : null;
      final ink = selected ? AppColors.onFill : (canBook ? AppColors.textPrimary : AppColors.textSecondary);
      return Semantics(
        button: canBook,
        enabled: canBook,
        selected: selected,
        label: '${DateFormat('EEEE d MMMM').format(d)}${av == null || canBook ? '' : ', ${av.shortReason}'}',
        excludeSemantics: true,
        onTap: onTap,
        child: AnimatedContainer(
          key: _spots.of('d$key'),
          duration: _calm ? Duration.zero : const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(color: selected ? AppColors.fill : AppColors.fill.withValues(alpha: 0), borderRadius: BorderRadius.circular(12)),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              // Smaller on narrow phones with large text.
              child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${d.day}',
                    style: AppText.labelMedium.copyWith(
                        fontSize: 15.5,
                        height: 1.2,
                        color: ink.withValues(alpha: av == null ? 0.5 : 1),
                        fontWeight: canBook ? FontWeight.w700 : FontWeight.w500,
                        decoration: av == DoctorAvailability.notScheduled || av == DoctorAvailability.ended ? TextDecoration.lineThrough : null,
                        decorationColor: ink)),
                const SizedBox(height: 5),
                SizedBox(
                  height: 5,
                  child: canBook || full
                      ? Container(
                          width: 18,
                          height: 4,
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                              color: selected ? AppColors.onFillMuted.withValues(alpha: 0.45) : AppColors.borderStrong, borderRadius: BorderRadius.circular(2)),
                          child: FractionallySizedBox(
                            widthFactor: fill,
                            heightFactor: 1,
                            child: DecoratedBox(
                                decoration: BoxDecoration(
                                    color: full ? AppColors.warning : (selected ? AppColors.onFill : AppColors.fill),
                                    borderRadius: BorderRadius.circular(2))),
                          ),
                        )
                      : av == DoctorAvailability.onLeave
                          ? Container(width: 5, height: 5, decoration: BoxDecoration(color: AppColors.warning, shape: BoxShape.circle))
                          : null,
                ),
              ])),
            ),
          ),
        ),
      );
    }

    if (_date == null) {
      return const EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'No dates available',
        message: 'This doctor has no open dates in the booking window. Please try another doctor.',
      );
    }
    Widget legend(Widget mark, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          mark,
          const SizedBox(width: 6),
          Text(text, style: AppText.labelSmall.copyWith(fontSize: 11.5, fontWeight: FontWeight.w600)),
        ]);
    final left = math.max(0, doctor.maxTokensPerDay - booked);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        decoration: BoxDecoration(
            color: AppColors.dark ? AppColors.background : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const SizedBox(width: 6),
            Expanded(child: Text(DateFormat('MMMM yyyy').format(month), style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700))),
            arrow(Icons.chevron_left_rounded, 'Previous month', monthIdx > 0 ? () => setState(() => _monthIdx = monthIdx - 1) : null),
            arrow(Icons.chevron_right_rounded, 'Next month', monthIdx < months.length - 1 ? () => setState(() => _monthIdx = monthIdx + 1) : null),
          ]),
          Row(children: [
            for (final w in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
              Expanded(
                child: Text(w, maxLines: 1, softWrap: false, textAlign: TextAlign.center, style: AppText.labelSmall.copyWith(fontSize: 11, fontWeight: FontWeight.w600)),
              ),
          ]),
          const SizedBox(height: 6),
          for (var w = 0; w < days.length; w += 7)
            SizedBox(
              height: 50,
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final d in days.skip(w).take(7)) Expanded(child: d == null ? const SizedBox.shrink() : cell(d)),
              ]),
            ),
          const SizedBox(height: Gap.sm),
          Divider(color: AppColors.border),
          const SizedBox(height: 10),
          Wrap(spacing: 18, runSpacing: 4, children: [
            legend(Container(width: 14, height: 4, decoration: BoxDecoration(color: AppColors.warning, borderRadius: BorderRadius.circular(2))), 'Full'),
            legend(Container(width: 5, height: 5, decoration: BoxDecoration(color: AppColors.warning, shape: BoxShape.circle)), 'On leave'),
            legend(Container(width: 12, height: 1.6, color: AppColors.textSecondary), 'No clinic'),
          ]),
        ]),
      ),
      const SizedBox(height: Gap.md),
      Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(isToday ? 'Today, ${Fmt.shortDay(_date!)}' : Fmt.shortDay(_date!),
              key: _spots.day, style: AppText.labelSmall.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(schedule == null ? '—' : Fmt.timeRange(schedule),
                    style: AppText.titleLarge.copyWith(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Text('$left left', style: AppText.titleMedium.copyWith(fontSize: 17, color: AppColors.accent, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 10),
          _bar(doctor.maxTokensPerDay == 0 ? 0 : booked / doctor.maxTokensPerDay),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text('$booked of ${doctor.maxTokensPerDay} booked', style: AppText.labelSmall.copyWith(fontSize: 13))),
            if (isToday && (selectedDay?.currentToken ?? 0) > 0)
              Text('Now serving ${doctor.tokenLabel(selectedDay!.currentToken)}', style: AppText.labelSmall.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
        ]),
      ),
    ]);
  }

  Widget _bar(double v) => TweenAnimationBuilder<double>(
        tween: Tween(end: v.clamp(0.0, 1.0)),
        duration: _calm ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
        builder: (_, v, _) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: AppColors.borderStrong.withValues(alpha: 0.6), color: AppColors.fill),
        ),
      );

  // ---------------------------------------------------------------- step 3

  String _wait(int m) => m <= 0 ? 'None' : (m < 60 ? '~${m}m' : '~${m ~/ 60}h${m % 60 == 0 ? '' : ' ${m % 60}m'}');

  /// Board P4 S-10: the doctor, today's queue, and the note that the number comes on confirm.
  Widget _confirmStep(Clinic clinic, Doctor doctor) {
    final isToday = _date == dayKey(pktNow());
    final day = ref.watch(queueDayProvider((doctorId: doctor.id, date: _date!))).value;
    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(36),
              child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: AppText.headline.copyWith(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
            )),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(doctor.name, style: AppText.labelLarge.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('${doctor.specialityEnum.label} · ${clinic.name}', style: AppText.labelSmall.copyWith(fontSize: 13.5)),
        ]),
      ),
      if (isToday && day != null) ...[
        const SizedBox(height: 22),
        Text('Queue today', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: Gap.md),
        Row(children: [
          stat('Now serving', day.currentToken == 0 ? '—' : doctor.tokenLabel(day.currentToken)),
          const SizedBox(width: Gap.sm),
          stat('Est. wait', _wait(estimatedWaitMinutes(day.waitingCount, doctor.avgConsultMinutes))),
          const SizedBox(width: Gap.sm),
          stat('Booked', '${day.bookedCount}/${doctor.maxTokensPerDay}'),
        ]),
        const SizedBox(height: 14),
        _bar(doctor.maxTokensPerDay == 0 ? 0 : day.bookedCount / doctor.maxTokensPerDay),
      ],
      const SizedBox(height: 20),
      Text('Your token number is given when you confirm.', style: AppText.labelSmall.copyWith(fontSize: 12.8, height: 1.5)),
    ]);
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Gap.md),
        decoration: BoxDecoration(color: AppColors.dangerContainer, borderRadius: BorderRadius.circular(Radii.button)),
        child: Row(children: [
          Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 20),
          const SizedBox(width: Gap.sm),
          Expanded(child: Text(text, style: AppText.bodyMedium.copyWith(color: AppColors.danger))),
        ]),
      );
}

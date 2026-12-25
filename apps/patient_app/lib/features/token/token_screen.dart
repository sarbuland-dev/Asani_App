import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/config/env.dart';
import '../../core/errors/app_exception.dart';
import '../../core/net/connectivity.dart';
import '../../core/widgets/drawn_map.dart';
import 'package:asani_ui/asani_ui.dart';
import '../../core/utils/launch.dart';
import '../../data/location_service.dart';
import '../../data/providers.dart';
import '../clinic/clinic_card.dart' show clinicInitials;
import '../../core/widgets/dead_end.dart';
import 'queue_line.dart';
import 'slip_actions.dart';
import 'slip_card.dart';
import 'visit_line.dart';
import '../../core/router/line_page.dart';

/// S-11 live token screen (PRD F-05; boards P5, P5b, P8). Notification target.
/// Two looks: live (green header with the numbers, the queue as a line, Live queue | Details tabs; also "Your turn
/// now" and "Your turn passed") and finished (the visit as a line). D-109.
class TokenScreen extends ConsumerStatefulWidget {
  const TokenScreen({super.key, required this.tokenId});
  final String tokenId;

  @override
  ConsumerState<TokenScreen> createState() => _TokenScreenState();
}

class _TokenScreenState extends ConsumerState<TokenScreen> {
  bool _details = false;

  /// True while the cancel request runs: the button shows the loader.
  bool _cancelling = false;

  @override
  Widget build(BuildContext context) {
    final tokenAsync = ref.watch(tokenProvider(widget.tokenId));
    final token = tokenAsync.value;
    if (tokenAsync.isLoading && token == null) {
      return LoadingScreen(
          message: 'Loading your token…', onRetry: () => ref.invalidate(tokenProvider(widget.tokenId)), onBack: () => leavePage(context));
    }
    if (token == null) {
      // A failed load is not the same as a token that does not exist (B8).
      if (tokenAsync.hasError) {
        return LoadErrorScreen(error: tokenAsync.error, onRetry: () => ref.invalidate(tokenProvider(widget.tokenId)));
      }
      return const NotFoundScreen(
          icon: Icons.confirmation_number_outlined, title: 'Token not found', message: 'This token is no longer available.');
    }
    final doctorAsync = ref.watch(doctorProvider(token.doctorId));
    final clinicAsync = ref.watch(clinicProvider(token.clinicId));
    final doctor = doctorAsync.value;
    final clinic = clinicAsync.value;
    if (doctor == null || clinic == null) {
      void retry() {
        ref.invalidate(doctorProvider(token.doctorId));
        ref.invalidate(clinicProvider(token.clinicId));
      }

      if (doctorAsync.hasError || clinicAsync.hasError) {
        return LoadErrorScreen(
          error: doctorAsync.error ?? clinicAsync.error,
          onRetry: retry,
        );
      }
      return LoadingScreen(message: 'Loading your token…', onRetry: retry, onBack: () => leavePage(context));
    }

    final status = token.status;
    // D-35: Skipped is paused (the clinic can recall it), not finished.
    if (status != TokenStatus.called && !status.isOpenForPatient) return _FinishedView(token: token, doctor: doctor, clinic: clinic);
    return _liveView(token, doctor, clinic);
  }

  Widget _liveView(Token token, Doctor doctor, Clinic clinic) {
    final pos = ref.watch(tokenPositionProvider(widget.tokenId)).value;
    final settings = ref.watch(settingsProvider).value;
    final status = token.status;
    final isToday = token.date == dayKey(pktNow());
    final session = pos?.day.sessionStatus;
    final skipped = status == TokenStatus.skipped;
    final onHold = status == TokenStatus.onHold;
    final called = status == TokenStatus.called;
    final queueOn = called || isToday && (session == SessionStatus.running || session == SessionStatus.paused);
    final s = token.patientSnapshot;
    final who = s.relation == Relation.self ? s.name : '${s.name} (${s.relation.label})';
    final schedule = doctor.scheduleOn(parseDayKey(token.date));
    final nowPkt = pktNow();
    final breakNow = isToday ? schedule?.breakAt(nowPkt.hour * 60 + nowPkt.minute) : null; // D-97

    final (chip, chipBg, chipFg) = skipped
        ? ('Turn passed', AppColors.warningContainer, AppColors.warningText)
        : onHold
            ? ('On hold', AppColors.warningContainer, AppColors.warningText)
            : !isToday
                ? (Fmt.shortDay(token.date), AppColors.raised, AppColors.accent)
                : switch (session) {
                    SessionStatus.running => breakNow == null
                        ? ('● Live', AppColors.raised, AppColors.accent)
                        : ('Back at ${Fmt.time(breakNow.end)}', AppColors.warningContainer, AppColors.warningText),
                    SessionStatus.paused => ('Paused', AppColors.warningContainer, AppColors.warningText),
                    SessionStatus.ended => ('Ended', AppColors.raised, AppColors.textSecondary),
                    _ => ('Today', AppColors.raised, AppColors.accent),
                  };

    final serving = called ? token.label : pos == null || pos.day.currentToken == 0 ? '—' : '${token.tokenPrefix}-${pos.day.currentToken}';
    final ahead = token.isNextUp || called ? 0 : pos?.ahead;

    Widget number(String label, String value, {CrossAxisAlignment align = CrossAxisAlignment.start, Color? color}) =>
        Column(crossAxisAlignment: align, children: [
          Text(label, style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted)),
          // A long wait shrinks inside the same height, so the three labels stay on one line.
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(46),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: AppText.displaySmall.copyWith(
                      fontSize: 42, height: 1.1, fontWeight: FontWeight.w700, color: color ?? AppColors.onPrimary)),
            ),
          ),
        ]);

    final List<Widget> numbers;
    if (queueOn && (skipped || onHold)) {
      numbers = [
        Expanded(child: number('Now serving', serving)),
        Expanded(child: number('Your token', token.label, align: CrossAxisAlignment.end, color: const Color(0xFFFCD9A8))),
      ];
    } else if (queueOn) {
      numbers = [
        Expanded(child: number('Now serving', serving)),
        Expanded(child: number('Ahead of you', ahead == null ? '—' : '$ahead', align: CrossAxisAlignment.center)),
        Expanded(
          child: token.isNextUp || called
              ? number('Your place', called ? 'Now' : 'Next', align: CrossAxisAlignment.end)
              : number('Est. wait', pos == null ? '—' : _shortWait(pos.waitMinutes), align: CrossAxisAlignment.end),
        ),
      ];
    } else {
      numbers = [
        Expanded(child: number('Your token', token.label)),
        Expanded(
          child: number(isToday ? 'Session' : Fmt.shortDay(token.date), schedule == null ? '—' : Fmt.timeRangeShort(schedule),
              align: CrossAxisAlignment.end),
        ),
      ];
    }

    final online = Env.isDemo || ref.watch(isOnlineProvider);
    final canCancel = token.status.canCancel && token.bookedByUserId != null;

    // The queue line: only on the day itself, while there is a queue to show.
    final showLine = pos != null && !onHold && (called || isToday && session != SessionStatus.ended);
    final servingNo = called ? token.number : pos?.day.currentToken ?? 0;
    final (title, sub) = _headline(token, doctor, ahead, pos, session);

    return StatusBarScrim(
      child: Scaffold(
        backgroundColor: AppColors.page,
        // The header is painted last: the line comes out from under it.
        body: Column(verticalDirection: VerticalDirection.up, children: [
          Expanded(
            child: Column(children: [
              Expanded(
                // Open at the top only, so the line can start under the round corner of the header.
                child: ClipRect(
                  clipper: const _OpenTop(),
                  child: SlideSwitcher(
                    index: _details ? 1 : 0,
                    child: _details
                        ? _DetailsTab(token: token, doctor: doctor, clinic: clinic)
                        : _queueTab(token, doctor, clinic, showLine, servingNo, pos, title, sub, session, schedule, isToday,
                            settings != null && !settings.notificationsAllowed),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, Gap.lg),
                  // Once you are called only Call clinic is left: Cancel shrinks away.
                  child: LayoutBuilder(
                    builder: (context, box) => Row(children: [
                      AnimatedContainer(
                        duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 600),
                        curve: Curves.easeInOutCubic,
                        width: canCancel ? box.maxWidth / 2 : 0,
                        height: 52,
                        clipBehavior: Clip.hardEdge,
                        decoration: const BoxDecoration(),
                        child: canCancel
                            ? OverflowBox(
                                alignment: Alignment.centerLeft,
                                minWidth: box.maxWidth / 2,
                                maxWidth: box.maxWidth / 2,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  // Walk-ins made at reception have no booker; only the clinic can cancel them (D-22).
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: AppColors.danger),
                                    // Cancelling needs internet (ARCHITECTURE.md §8).
                                    onPressed: online && !_cancelling ? () => _cancel(context, token) : null,
                                    child: _cancelling
                                        ? const BusyLabel('Cancelling…')
                                        : Text(online ? 'Cancel token' : 'Needs internet', maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              )
                            : null,
                      ),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                          onPressed: _cancelling ? null : () => callNumber(context, clinic.phone),
                          child: const Text('Call clinic'),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
          Container(
            decoration: AppColors.headerBox(Radii.header),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, Gap.sm, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const HeaderBackButton(),
                    Expanded(
                      child: Column(children: [
                        Text('Token ${token.label}',
                            style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700)),
                        Text('$who · ${isToday ? 'Today' : Fmt.shortDay(token.date)}',
                            style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text(chip, style: AppText.labelSmall.copyWith(color: chipFg, fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                  const SizedBox(height: 18),
                  Semantics(
                    container: true,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: numbers),
                  ),
                  const SizedBox(height: Gap.sm),
                  Row(children: [
                    _tab('Live queue', !_details, () => setState(() => _details = false)),
                    _tab('Details', _details, () => setState(() => _details = true)),
                  ]),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  /// The two lines above the queue: where you stand, in words.
  (String, String) _headline(Token token, Doctor doctor, int? ahead, TokenPosition? pos, SessionStatus? session) {
    if (token.status == TokenStatus.called) return ('Your turn now', 'Please go to ${doctor.name}');
    if (token.status == TokenStatus.skipped) {
      final now = pos?.day.currentToken ?? 0;
      return ('Your turn passed', now == 0 ? 'Go to reception. Your place is kept.' : 'Go to reception. Your place after ${token.tokenPrefix}-$now is kept.');
    }
    if (token.isNextUp) return ("You're next", 'Checked in at ${DateFormat('h:mm a').format(token.priorityAt!)}. Stay near the room.');
    if (ahead == null) return ('Your place', '');
    final running = session == SessionStatus.running;
    final someone = (pos?.day.currentToken ?? 0) > 0;
    final title = running && (ahead == 1 || ahead == 0 && someone)
        ? "You're next"
        : ahead == 0
            ? 'Nobody ahead of you'
            : '$ahead ahead of you';
    final sub = switch (session) {
      SessionStatus.running => ahead == 0 ? 'Stay near the room.' : _about(pos!.waitMinutes),
      SessionStatus.paused => 'Queue is paused for a moment.',
      SessionStatus.ended => 'Session ended.',
      _ => () {
          final s = doctor.scheduleOn(pktNow());
          return "Doctor hasn't started yet.${s == null ? '' : ' Session starts at ${Fmt.time(s.start)}.'}";
        }(),
    };
    return (title, sub);
  }

  Widget _queueTab(Token token, Doctor doctor, Clinic clinic, bool showLine, int servingNo, TokenPosition? pos, String title, String sub,
      SessionStatus? session, DaySchedule? schedule, bool isToday, bool alertsOff) {
    final skipped = token.status == TokenStatus.skipped;
    final onHold = token.status == TokenStatus.onHold;
    final pad = EdgeInsets.fromLTRB(showLine ? 32 : 20, 0, 20, 0);
    final cards = Entrance.list([
      if (onHold && isToday) const _OnHoldCard(),
      if (!isToday && token.status != TokenStatus.called)
        _note(Icons.event_available_outlined,
            'Booked for ${Fmt.relativeDay(token.date)}${schedule == null ? '' : ', session ${Fmt.timeRange(schedule)}'}. '
            'The live queue shows here on that day.'),
      if (isToday && !showLine && !onHold && session == SessionStatus.ended) _note(Icons.info_outline_rounded, 'Session ended.'),
      Padding(padding: pad, child: _ClinicRow(clinic: clinic, doctor: doctor)),
      Padding(
        padding: pad.copyWith(top: Gap.md),
        child: Semantics(
          button: true,
          label: 'Map. Directions to ${clinic.name}',
          excludeSemantics: true,
          onTap: () => openDirections(context, clinic),
          child: GestureDetector(
            onTap: () => openDirections(context, clinic),
            child: DrawnMap(label: clinic.name.split(' ').first),
          ),
        ),
      ),
      Padding(padding: pad.copyWith(top: Gap.md), child: _ReceptionCard(token: token)),
      if (alertsOff)
        Padding(
          padding: pad.copyWith(top: Gap.md),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(
                child: Text('Notifications are off. You might miss your turn.',
                    style: AppText.labelSmall.copyWith(color: AppColors.warningText, fontSize: 13)),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.warningText),
                onPressed: () => context.push('/notifications'),
                child: const Text('Turn on'),
              ),
            ]),
          ),
        ),
    ]);
    if (!showLine) return ListView(clipBehavior: Clip.none, padding: const EdgeInsets.only(bottom: Gap.lg), children: cards);
    return SingleChildScrollView(
      clipBehavior: Clip.none,
      child: LineEnd(shape: LineShape.point, at: const Offset(14, 0), way: const [352, 520, 14], child: QueueLine(
        prefix: token.tokenPrefix,
        mine: token.number,
        serving: servingNo,
        active: pos?.day.activeNumbers ?? const [],
        passed: skipped,
        nextUp: token.isNextUp,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ...cards,
          Padding(
            padding: const EdgeInsets.fromLTRB(34, 18, 20, 0),
            child: Semantics(
              liveRegion: true,
              container: true,
              child: AnimatedSwitcher(
                duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 280),
                layoutBuilder: (now, old) => Stack(alignment: Alignment.topLeft, children: [...old, ?now]),
                child: SizedBox(
                  key: ValueKey('$title|$sub'),
                  width: double.infinity,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        style: AppText.titleLarge.copyWith(
                            fontWeight: FontWeight.w800, letterSpacing: -0.4, color: skipped ? AppColors.warningText : AppColors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(sub, style: AppText.labelSmall.copyWith(fontSize: 13.5)),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: QueueLine.queueHeight),
        ]),
      )),
    );
  }

  String _about(int minutes) => minutes <= 0 ? 'Any moment' : Fmt.wait(minutes).replaceFirst('~', 'About');

  String _shortWait(int minutes) => minutes < 60 ? '${minutes}m' : '${minutes ~/ 60}h${minutes % 60 == 0 ? '' : ' ${minutes % 60}m'}';

  Widget _tab(String label, bool on, VoidCallback onTap) => Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 49),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: on ? AppColors.onPrimary : Colors.transparent, width: 3)),
              ),
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: AppText.labelMedium.copyWith(
                      color: on ? AppColors.onPrimary : AppColors.primarySoft, fontWeight: on ? FontWeight.w700 : FontWeight.w600)),
            ),
          ),
        ),
      );

  Widget _note(IconData icon, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, Gap.md, 20, 0),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: AppColors.accent),
            const SizedBox(width: Gap.sm),
            Expanded(child: Text(text, style: AppText.labelSmall.copyWith(color: AppColors.textPrimary, fontSize: 13, height: 1.45))),
          ]),
        ),
      );

  Future<void> _cancel(BuildContext context, Token token) async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel token ${token.label}?',
      message: 'Your place in the queue will be given up. This cannot be undone.',
      confirmLabel: 'Cancel token',
      cancelLabel: 'Keep it',
      danger: true,
    );
    if (!ok || !mounted) return;
    // The button shows the loader while the server works (board P9).
    setState(() => _cancelling = true);
    try {
      await ref.read(tokenRepositoryProvider).cancelToken(token.id);
      if (context.mounted) showSnack(context, 'Token ${token.label} cancelled.');
    } catch (e) {
      if (context.mounted) showSnack(context, AppException.messageOf(e));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }
}

/// Clinic tile, name, distance and doctor, with a directions button.
class _ClinicRow extends ConsumerWidget {
  const _ClinicRow({required this.clinic, required this.doctor});
  final Clinic clinic;
  final Doctor doctor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(userLocationProvider).value;
    final km = me == null || clinic.location == null ? null : distanceKm(me, clinic.location!);
    return Padding(
      padding: const EdgeInsets.only(top: Gap.lg),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(12)),
          child: Text(clinicInitials(clinic.name), style: AppText.labelMedium.copyWith(color: AppColors.accent, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(clinic.name, style: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
            Text('${km == null ? clinic.area : '${km.toStringAsFixed(1)} km'} · ${doctor.name}',
                style: AppText.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        Semantics(
          button: true,
          label: 'Directions',
          excludeSemantics: true,
          onTap: () => openDirections(context, clinic),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => openDirections(context, clinic),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: Ink(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: AppColors.fill, borderRadius: BorderRadius.circular(10)),
                    child: Icon(Icons.near_me_outlined, size: 18, color: AppColors.onFill),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Board P5 "At reception": the big code, the instruction and Show slip in one row.
class _ReceptionCard extends StatelessWidget {
  const _ReceptionCard({required this.token});
  final Token token;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(20), boxShadow: AppColors.cardShadow),
        child: Row(children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(token.label, style: AppText.titleLarge.copyWith(fontSize: 27, color: AppColors.accent, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            ),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            flex: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('At reception', style: AppText.labelLarge.copyWith(fontSize: 15.5, fontWeight: FontWeight.w700)),
              Text('Show this at the counter', style: AppText.labelSmall.copyWith(fontSize: 12.5, height: 1.35)),
            ]),
          ),
          const SizedBox(width: Gap.sm),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size(0, kMinTap), padding: const EdgeInsets.symmetric(horizontal: 18), textStyle: AppText.labelMedium.copyWith(fontWeight: FontWeight.w700)),
            onPressed: () => context.push('/token/${token.id}/slip'),
            child: const Text('Show slip'),
          ),
        ]),
      );
}

/// Lets a page draw above its own top edge (the line under the header's round corner), but not past the other sides.
class _OpenTop extends CustomClipper<Rect> {
  const _OpenTop();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -40, size.width, size.height);

  @override
  bool shouldReclip(_OpenTop old) => false;
}

/// D-37: amber note while the reception has the token On hold. No push.
class _OnHoldCard extends StatelessWidget {
  const _OnHoldCard();

  @override
  Widget build(BuildContext context) => _amber(
        Icons.pause_circle_outline_rounded,
        "You're on hold",
        "The reception paused your turn. You'll be called when they're ready.",
      );
}

Widget _amber(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.warningContainer, AppColors.dark ? const Color(0xFF3A2F18) : const Color(0xFFFDE6C4)]),
          border: Border.all(color: AppColors.dark ? const Color(0xFF6B5326) : const Color(0xFFF5C98A)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: AppColors.warning, borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, size: 26, color: AppColors.surface),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.labelLarge.copyWith(fontSize: 17, color: AppColors.warningText, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(text, style: AppText.bodyMedium.copyWith(color: AppColors.warningText, height: 1.45)),
            ]),
          ),
        ]),
      ),
    );

/// Board P5b Details tab: who / doctor / clinic / date, and the 4 alerts.
class _DetailsTab extends StatelessWidget {
  const _DetailsTab({required this.token, required this.doctor, required this.clinic});
  final Token token;
  final Doctor doctor;
  final Clinic clinic;

  @override
  Widget build(BuildContext context) {
    final s = token.patientSnapshot;
    final age = s.age();
    final schedule = doctor.scheduleOn(parseDayKey(token.date));
    Widget row(IconData icon, String label, String value, {Widget? trailing, bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: AppColors.raised))),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 16, color: AppColors.accent),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: AppText.labelSmall.copyWith(fontSize: 11)),
                Text(value, style: AppText.labelMedium.copyWith(fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
            ),
            ?trailing,
          ]),
        );

    final steps = [
      (QueueStep.threeAhead, '3', '3 patients ahead of you'),
      (QueueStep.twoAhead, '2', '2 patients ahead of you'),
      (QueueStep.oneAhead, '1', "You're next"),
      (QueueStep.called, '✓', 'Your turn now'),
    ];
    final nextIdx = steps.indexWhere((x) => !token.notified.contains(x.$1));

    return ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, Gap.lg), children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppColors.cardShadow),
        child: Column(children: [
          row(Icons.person_outline_rounded, 'Patient',
              '${s.name}${s.relation == Relation.self ? '' : ' · ${s.relation.label}'}${age == null ? '' : ' · $age ${s.gender.short}'}'),
          row(Icons.medical_services_outlined, 'Doctor', '${doctor.name} · ${doctor.specialityEnum.label}'),
          row(Icons.local_hospital_outlined, 'Clinic', '${clinic.name} · ${clinic.address}'),
          row(
            Icons.calendar_today_outlined,
            'Date and session',
            '${Fmt.shortDay(token.date)}${schedule == null ? '' : ' · ${Fmt.timeRange(schedule)}'}',
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('Booked', style: AppText.labelSmall.copyWith(fontSize: 11)),
              Text(DateFormat('h:mm a').format(token.createdAt), style: AppText.labelSmall.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
            ]),
            last: true,
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Text('Alerts for this token', style: AppText.labelMedium.copyWith(fontSize: 13, color: AppColors.textSecondary)),
      const SizedBox(height: Gap.sm),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppColors.cardShadow),
        child: Column(children: [
          _TimelineRow(dot: '✓', title: 'Token booked', sub: DateFormat('h:mm a').format(token.createdAt), done: true, line: true),
          for (var i = 0; i < steps.length; i++)
            _TimelineRow(
              dot: steps[i].$2,
              title: steps[i].$3,
              // D-50: "Sent 6:05 PM" when the time is known; a skipped step (N-3) shows "Skipped".
              sub: token.notified.contains(steps[i].$1)
                  ? (token.notifiedAt[steps[i].$1] == null ? 'Skipped' : 'Sent ${DateFormat('h:mm a').format(token.notifiedAt[steps[i].$1]!)}')
                  : (i == nextIdx ? 'Coming next' : null),
              done: token.notified.contains(steps[i].$1),
              next: i == nextIdx,
              line: i < steps.length - 1,
            ),
        ]),
      ),
    ]);
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.dot, required this.title, this.sub, required this.done, this.next = false, required this.line});
  final String dot;
  final String title;
  final String? sub;
  final bool done;
  final bool next;
  final bool line;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = done
        ? (AppColors.fill, AppColors.onFill)
        : next
            ? (AppColors.primaryContainer, AppColors.accent)
            : (AppColors.raised, AppColors.textMuted);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 22,
          child: Column(children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                boxShadow: next ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), spreadRadius: 4)] : null,
              ),
              child: Text(dot, style: AppText.labelSmall.copyWith(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
            if (line) Expanded(child: Container(width: 2, color: done ? AppColors.accent : AppColors.border)),
          ]),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: AppText.labelMedium.copyWith(
                      fontSize: 13, fontWeight: FontWeight.w700, color: done || next ? AppColors.textPrimary : AppColors.textSecondary)),
              if (sub != null)
                Text(sub!,
                    style: AppText.labelSmall.copyWith(
                        fontSize: 11, color: next ? AppColors.accent : AppColors.textSecondary, fontWeight: next ? FontWeight.w600 : FontWeight.w500)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Board P5 finished visit (D-109): cream header with the token and a status chip, the visit drawn as a line, the
/// follow-up if there is one, and Share slip / Book again. Completed, no-show and cancelled.
class _FinishedView extends ConsumerWidget {
  const _FinishedView({required this.token, required this.doctor, required this.clinic});
  final Token token;
  final Doctor doctor;
  final Clinic clinic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = token.status;
    final s = token.patientSnapshot;
    final edge = switch (status) {
      TokenStatus.cancelled => AppColors.danger,
      TokenStatus.noShow => AppColors.warningText,
      _ => null,
    };
    final followUp = (ref.watch(myFollowUpsProvider).value ?? const <FollowUp>[])
        .where((f) => f.patientId == token.patientId && f.doctorId == token.doctorId && f.dueDate.compareTo(token.date) > 0)
        .firstOrNull;
    final days = followUp == null ? 0 : parseDayKey(followUp.dueDate).difference(parseDayKey(token.date)).inDays;
    final header = Container(
      decoration: BoxDecoration(
        color: AppColors.raised,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, Gap.sm, 24, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Material(
                color: AppColors.borderStrong.withValues(alpha: AppColors.dark ? 1 : 0.6),
                shape: const CircleBorder(),
                child: Semantics(
                  button: true,
                  label: 'Back',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: SizedBox.square(dimension: kMinTap, child: Icon(Icons.chevron_left_rounded, color: AppColors.textPrimary, size: 28)),
                  ),
                ),
              ),
              Expanded(
                child: Text(Fmt.shortDay(token.date),
                    textAlign: TextAlign.center, style: AppText.labelMedium.copyWith(color: AppColors.textSecondary)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                decoration: BoxDecoration(
                  color: edge == null ? AppColors.fill : null,
                  border: Border.all(color: edge ?? AppColors.fill, width: 2),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(status.label,
                    style: AppText.labelSmall.copyWith(color: edge ?? AppColors.onFill, fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Text(token.label,
                  style: AppText.displaySmall.copyWith(color: AppColors.accent, fontSize: 42, fontWeight: FontWeight.w800, letterSpacing: -2)),
              const SizedBox(width: Gap.lg),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleMedium.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text('${doctor.name} · ${clinic.name}', maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.labelSmall.copyWith(fontSize: 13, height: 1.4)),
                ]),
              ),
            ]),
          ]),
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppColors.dark ? kStatusBarLight : kStatusBarDark,
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: Column(children: [
          header,
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const SizedBox(height: Gap.sm),
                    LineEnd(shape: LineShape.point, at: const Offset(195, 60), way: const [352, 420, 40], child: VisitLine(token: token)),
                    if (followUp != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, Gap.sm, 24, 0),
                        child: Entrance(
                          index: 7,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                            decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(20)),
                            child: Row(children: [
                              Container(width: 10, height: 38, decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(5))),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('Follow-up ${Fmt.shortDay(followUp.dueDate)}', style: AppText.titleMedium.copyWith(fontSize: 17, fontWeight: FontWeight.w800)),
                                  Text('$days ${days == 1 ? 'day' : 'days'} after this visit', style: AppText.labelSmall.copyWith(fontSize: 13)),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    const SizedBox(height: Gap.sm),
                  ]),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, Gap.lg),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), side: BorderSide(color: AppColors.accent, width: 1.5)),
                    onPressed: () => shareSlip(context, ref, SlipCard.live(token, doctor, clinic)),
                    child: const Text('Share slip'),
                  ),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () => context.push('/book/${token.clinicId}/${token.doctorId}?patient=${token.patientId}'),
                    // Shrinks a little on narrow phones instead of cutting the words.
                    child: FittedBox(
                        fit: BoxFit.scaleDown, child: Text(token.cancelledByClinic ? 'Book another day' : 'Book again', maxLines: 1)),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

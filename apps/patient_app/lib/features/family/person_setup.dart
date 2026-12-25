import 'dart:async';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app.dart' show scaffoldMessengerKey;
import '../../core/errors/app_exception.dart';
import '../../core/router/reveal.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/line_header.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../auth/login_stage.dart';
import '../photos/photo_flow.dart';
import '../photos/portrait.dart';
import 'person_fields.dart';
import '../../core/widgets/dead_end.dart';
import '../../data/keep_data.dart';

/// S-04 "Your profile" at the first login ([me]) and S-14 "Add family member" (board P17, D-109): the details first, then
/// a photo or Skip, on one page. The profile is saved on Continue (one phone = one app account, `phone-taken`); the photo
/// goes up afterwards. The line that holds the fields runs on, draws a head and shoulders round the person's letters, and
/// at the end closes into a ring that opens as Home (or the page this was opened from).
class PersonSetup extends ConsumerStatefulWidget {
  const PersonSetup({super.key, this.me = false, this.relation, this.toBooking = false});
  final bool me;

  /// Already chosen on the page before ("Wife or husband").
  final Relation? relation;
  final bool toBooking;

  @override
  ConsumerState<PersonSetup> createState() => _PersonSetupState();
}

class _PersonSetupState extends ConsumerState<PersonSetup> with SingleTickerProviderStateMixin {
  late final _draft = widget.me ? PersonDraft.me() : PersonDraft.member(relation: widget.relation);

  /// 0 the details, 1 the photo step.
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 1250));
  late final _run = CurvedAnimation(parent: _move, curve: const Interval(0, 0.5));
  final _portrait = GlobalKey<PortraitViewState>();
  late final _ending = ref.read(loginEndingProvider.notifier);
  bool _saving = false, _photoStep = false, _done = false, _ignoreDuplicate = false;
  Uint8List? _photo;
  Patient? _saved;
  String? _error;

  @override
  void dispose() {
    // Never leaves the router waiting.
    if (widget.me && _photoStep && !_done) scheduleMicrotask(_ending.release);
    _run.dispose();
    _move.dispose();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (!_draft.valid || _saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    // The account is ready as soon as this is saved; the router waits for the photo step.
    if (widget.me) _ending.hold();
    try {
      if (widget.me) {
        await ref
            .read(authRepositoryProvider)
            .createProfile(name: _draft.cleanName, age: _draft.ageValue!, gender: _draft.gender!, phone: _draft.phone.text);
      } else {
        _saved = await ref.read(patientRepositoryProvider).addPatient(
            name: _draft.cleanName, age: _draft.ageValue, gender: _draft.gender!, relation: _draft.relation!, patientPhone: _draft.phoneE164);
      }
      if (!mounted) return;
      setState(() => _photoStep = true);
      if (Motion.reduced(context)) {
        _move.value = 1;
      } else {
        unawaited(playQuiet(_move.forward()));
      }
    } catch (e) {
      if (widget.me) _ending.release();
      if (!mounted) return;
      final code = e is AppException ? e.code : '';
      if (widget.me && (code == 'phone-taken' || code == 'invalid-phone')) {
        _draft.phoneError = AppException.messageOf(e);
      } else {
        setState(() => _error = AppException.messageOf(e));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pick(PhotoSource source) async {
    final jpeg = await choosePhoto(context, source, name: _draft.cleanName);
    if (jpeg == null || !mounted || _done) return;
    setState(() => _photo = jpeg);
    _portrait.currentState?.fromRing();
    unawaited(_savePhoto(ref.read(patientRepositoryProvider), ref.read(photoRepositoryProvider), _saved?.id, jpeg));
    if (!Motion.reduced(context)) await Future<void>.delayed(const Duration(milliseconds: 700));
    await _finish();
  }

  /// The photo needs the new profile's id, so it goes up right after the profile exists.
  static Future<void> _savePhoto(PatientRepository patients, PhotoRepository photos, String? id, Uint8List jpeg) async {
    try {
      id ??= (await patients.watchMyPatients().firstWhere((l) => l.any((p) => p.isSelf)).timeout(const Duration(seconds: 20))).firstWhere((p) => p.isSelf).id;
      await photos.save(id, jpeg);
    } catch (e) {
      AppLogger.warn('first photo not saved: $e');
      scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('We could not save the photo. You can add it from the Family tab.')));
    }
  }

  Future<void> _finish() async {
    if (_done || !mounted) return;
    setState(() => _done = true);
    final still = Motion.reduced(context);
    await Future<void>.delayed(Duration(milliseconds: still ? 900 : 1300));
    if (!mounted) return;
    if (!still) {
      await _portrait.currentState?.close();
      if (!mounted) return;
      final ring = _portrait.currentState?.ringOnScreen();
      if (ring != null) PageReveal.ring(ring.center, ring.radius, leave: !widget.me);
    }
    if (widget.me) {
      _ending.release();
    } else {
      _leave(_saved);
    }
  }

  void _leave(Patient? p) {
    // The ring opens this page only once.
    if (PageReveal.center != null) {
      AsaniPageTransitionsBuilder.hold++;
      Timer(const Duration(milliseconds: 700), () {
        AsaniPageTransitionsBuilder.hold--;
        PageReveal.center = null;
      });
    }
    if (context.canPop()) {
      context.pop(p);
    } else {
      context.go('/family');
    }
  }

  void _back() {
    if (_saving) return;
    if (widget.me) {
      unawaited(ref.read(authRepositoryProvider).signOut());
    } else {
      _leave(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = _draft.cleanName.split(' ').first;
    final (title, sub) = _done
        ? (widget.me ? ('All set', 'Your account is ready') : ('Added', '$first is in your family now'))
        : _photoStep
            ? (widget.me ? 'Put a face to your profile' : "$first's photo", 'Step 2 of 2')
            : (widget.me ? ('Your profile', 'Step 1 of 2 · this is how clinics will see you') : ('Add family member', 'Step 1 of 2 · details'));
    return PopScope(
      canPop: !_photoStep && !widget.me && !_saving,
      onPopInvokedWithResult: (left, _) {
        // The profile is saved by now: Back on the photo step means "no photo".
        if (!left && _photoStep) unawaited(_finish());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: kStatusBarLight,
        child: Scaffold(
          backgroundColor: AppColors.page,
          body: Column(children: [
            LineHeader(
              title: title,
              subtitle: sub,
              back: !_photoStep,
              onBack: _back,
              action: _photoStep && !_done ? 'Skip' : null,
              onAction: () => unawaited(_finish()),
            ),
            Expanded(
              child: ClipRect(
                child: LayoutBuilder(
                  builder: (context, box) => AnimatedBuilder(
                    animation: _move,
                    builder: (context, form) {
                      final cam = LineKit.io(_move.value);
                      return Stack(fit: StackFit.expand, children: [
                        if (cam < 1)
                          IgnorePointer(ignoring: _photoStep, child: Transform.translate(offset: Offset(0, -cam * box.maxHeight), child: form)),
                        if (_photoStep)
                          Transform.translate(
                            offset: Offset(0, (1 - cam) * box.maxHeight),
                            child: PortraitView(
                              key: _portrait,
                              initials: Fmt.initials(_draft.cleanName),
                              photo: _photo,
                              wait: const Duration(milliseconds: 550),
                              tick: _done,
                              title: _done ? (widget.me ? 'Welcome, $first' : '$first is added') : _draft.cleanName,
                              caption: _done
                                  ? (widget.me ? 'Opening Home' : (widget.toBooking ? 'Back to your booking' : 'Opening Family'))
                                  : 'Add a photo, or keep ${widget.me ? 'your' : 'the'} letters',
                            ),
                          ),
                      ]);
                    },
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: PersonFields(draft: _draft, enabled: !_saving && !_photoStep, run: _run, underName: _duplicateNote()),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _footer(),
          ]),
        ),
      ),
    );
  }

  Widget _footer() => Padding(
        padding: EdgeInsets.fromLTRB(24, Gap.sm, 24, bottomClearance(context, Gap.xl)),
        child: AnimatedSwitcher(
          duration: Motion.reduced(context) ? Duration.zero : const Duration(milliseconds: 300),
          child: _done
              ? const SizedBox(key: ValueKey(2), height: 54, width: double.infinity)
              : _photoStep
                  ? CameraGallery(key: const ValueKey(1), onCamera: () => _pick(PhotoSource.camera), onGallery: () => _pick(PhotoSource.gallery))
                  : Column(key: const ValueKey(0), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_error != null) ...[
                        Semantics(liveRegion: true, child: Text(_error!, style: AppText.bodyMedium.copyWith(color: AppColors.dangerText))),
                        const SizedBox(height: Gap.sm),
                      ],
                      ListenableBuilder(
                        listenable: _draft,
                        builder: (context, _) => FilledButton(
                          onPressed: _saving ? () {} : (_draft.valid ? _continue : null),
                          child: _saving ? const BusyLabel('Saving…') : const Text('Continue'),
                        ),
                      ),
                    ]),
        ),
      );

  /// A close name match in the same family.
  Widget? _duplicateNote() {
    if (widget.me) return null;
    final patients = ref.watch(myPatientsProvider).value ?? const <Patient>[];
    return ListenableBuilder(
      listenable: _draft,
      builder: (context, _) {
        final n = _draft.cleanName.toLowerCase();
        final dup = _ignoreDuplicate || _photoStep || n.length < 3
            ? null
            : patients.where((p) {
                final o = p.nameLower;
                return o == n || o.startsWith(n) || n.startsWith(o) || _distance(o, n) <= 2;
              }).firstOrNull;
        if (dup == null) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(top: Gap.sm),
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 2),
          decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text.rich(TextSpan(style: AppText.labelSmall.copyWith(color: AppColors.warningText), children: [
              TextSpan(text: dup.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: ' is already in your family.'),
            ])),
            Wrap(alignment: WrapAlignment.end, children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.warningText),
                onPressed: () => setState(() => _ignoreDuplicate = true),
                child: const Text('Add anyway'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.warningText),
                onPressed: () => _leave(dup),
                child: const Text('Use existing'),
              ),
            ]),
          ]),
        );
      },
    );
  }

  static int _distance(String a, String b) {
    if ((a.length - b.length).abs() > 2) return 3;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = [i, ...List.filled(b.length, 0)];
      for (var j = 1; j <= b.length; j++) {
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }
}

/// S-14 "Edit details" (board P17b): the same fields, all ticked already.
class EditPersonScreen extends ConsumerWidget {
  const EditPersonScreen({super.key, required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(myPatientsProvider);
    void retry() => ref.invalidate(myPatientsProvider);
    if (all.failed) return LoadErrorScreen(error: all.error, onRetry: retry);
    final patient = all.value?.where((p) => p.id == patientId).firstOrNull;
    return patient == null ? LoadingScreen(onRetry: retry, onBack: () => leavePage(context)) : _EditPerson(patient: patient);
  }
}

class _EditPerson extends ConsumerStatefulWidget {
  const _EditPerson({required this.patient});
  final Patient patient;

  @override
  ConsumerState<_EditPerson> createState() => _EditPersonState();
}

class _EditPersonState extends ConsumerState<_EditPerson> {
  late final _draft = PersonDraft.member(existing: widget.patient);
  bool _saving = false, _saved = false, _removing = false;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _saved || _removing || !_draft.valid) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final p = widget.patient;
    try {
      await ref.read(patientRepositoryProvider).updatePatient(
            p.copyWith(name: _draft.cleanName, gender: _draft.gender, relation: p.isSelf ? Relation.self : _draft.relation, patientPhone: _draft.phoneE164),
            age: _draft.ageValue,
          );
      if (!mounted) return;
      setState(() => _saved = true);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (mounted) context.canPop() ? context.pop() : context.go('/family');
    } catch (e) {
      if (mounted) setState(() => _error = AppException.messageOf(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    if (_removing) return;
    final p = widget.patient;
    final photos = ref.read(photoRepositoryProvider), people = ref.read(patientRepositoryProvider);
    final ok = await confirmDialog(
      context,
      title: 'Remove ${p.name}?',
      message: 'You will not be able to book for this profile. Past visits stay with the clinic.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _removing = true;
      _error = null;
    });
    try {
      // The photo goes first: afterwards the profile is no longer the account's to write to.
      await photos.remove(p.id).catchError((Object _) {});
      await people.removePatient(p.id);
      if (mounted) context.go('/family');
    } catch (e) {
      if (!mounted) return;
      setState(() => _removing = false);
      showSnack(context, AppException.messageOf(e));
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: kStatusBarLight,
        child: Scaffold(
          backgroundColor: AppColors.page,
          body: Column(children: [
            LineHeader(title: 'Edit details', subtitle: widget.patient.name),
            Expanded(
              child: ClipRect(child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: PersonFields(
                      draft: _draft,
                      enabled: !_saving && !_saved && !_removing,
                      after: widget.patient.isSelf
                          ? null
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(foregroundColor: AppColors.dangerText),
                                onPressed: _saving || _saved ? null : (_removing ? () {} : _remove),
                                icon: _removing ? null : const Icon(Icons.delete_outline_rounded),
                                label: _removing ? const BusyLabel('Removing…') : const Text('Remove profile'),
                              ),
                            ),
                    ),
                  ),
                ),
              )),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, Gap.sm, 24, bottomClearance(context, Gap.xl)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_error != null) ...[
                  Semantics(liveRegion: true, child: Text(_error!, style: AppText.bodyMedium.copyWith(color: AppColors.dangerText))),
                  const SizedBox(height: Gap.sm),
                ],
                ListenableBuilder(
                  listenable: _draft,
                  builder: (context, _) => FilledButton(
                    onPressed: _saving || _saved ? () {} : (_draft.changed && _draft.valid && !_removing ? _save : null),
                    child: _saved
                        ? const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check_rounded, size: 22), SizedBox(width: 8), Text('Saved')])
                        : _saving
                            ? const BusyLabel('Saving…')
                            : const Text('Save changes'),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
}

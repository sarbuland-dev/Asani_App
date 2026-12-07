import 'dart:async';
import 'dart:math';

import 'package:asani_core/asani_core.dart';

import '../core/errors/app_exception.dart';
import 'clinic_repository.dart';
import 'models.dart';

/// In-memory clinic backend for demo mode (same idea as the patient app's
/// demo backend, D-11). Data is seeded around "now" in Pakistan time so the
/// queue is always live. Nothing is saved: a page reload starts fresh.
///
/// Demo accounts (password `asani123`) are listed in apps/clinic_web/README.md.
class DemoClinicRepository implements ClinicRepository {
  @override
  void reconnect() {} // everything is in memory

  DemoClinicRepository({bool simulate = true}) {
    _seed();
    if (simulate) _sim = Timer.periodic(const Duration(seconds: 50), (_) => _simulateAppBooking());
  }

  static const demoPassword = 'asani123';
  static const _letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  final _changes = StreamController<void>.broadcast();
  final _rnd = Random(7);
  Timer? _sim;

  final _clinics = <String, ClinicAccount>{};
  final _doctors = <String, Doctor>{};
  final _days = <String, QueueDay>{}; // doctorId|date
  final _tokens = <String, QueueToken>{};
  final _byClinicDate = <String, List<String>>{}; // clinicId|date → token ids
  final _patients = <String, Patient>{};
  final _patientClinics = <String, Set<String>>{}; // patients.clinicIds
  final _followUps = <String, FollowUp>{};
  final _staff = <String, UserAccount>{};
  final _passwords = <String, String>{}; // email -> password (demo only)
  final _addedAt = <String, DateTime>{}; // doctorId -> added (D-19)
  final _pmdc = <String, String>{};
  final _pins = <String, ({String pin, int failed, DateTime? lockedUntil, DateTime? unlockedUntil})>{}; // D-41 (demo: plain) // doctorId -> PMDC number, admin-only (D-33)
  final _suggestions = <String, LinkSuggestion>{}; // pairId -> suggestion (D-32)
  final _invoices = <String, Invoice>{};
  final _activity = <ActivityLog>[];
  final _notifications = <AdminNotification>[];
  final _failedLogins = <String, int>{};
  final _undo = <String, _UndoNext>{};
  AdminSettings _settings = const AdminSettings();
  UserAccount? _user;
  int _seq = 0;

  void dispose() {
    _sim?.cancel();
    _changes.close();
  }

  DateTime get _now => pktNow();
  String get _today => dayKey(_now);
  String _id(String prefix) => '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';
  void _notify() => _changes.add(null);

  Future<void> _latency([int ms = 180]) => Future<void>.delayed(Duration(milliseconds: ms));

  /// Who did it, as logs show it: "Sarbuland (Super Admin)" or "Al-Shifa Clinic (clinic login)".
  String get _actor => _user == null ? 'System' : '${_actorName(_user!)} (${_user!.isClinic ? 'clinic login' : _user!.role.label})';

  /// The whole clinic shares one login, so the actor is the clinic (PRD §4.1).
  String _actorName(UserAccount u) => u.isClinic ? (_clinics[u.clinicId]?.clinic.name ?? u.name) : u.name;

  void _log(String? clinicId, String action, String target) {
    final u = _user;
    _activity.insert(
      0,
      ActivityLog(
        id: _id('log'),
        clinicId: clinicId,
        actorName: u == null ? 'System' : _actorName(u),
        actorRole: u?.role ?? UserRole.superAdmin,
        action: action,
        target: target,
        at: _now,
      ),
    );
  }

  UserAccount _requireUser() => _user ?? (throw AppException.notAllowed);

  void _requireWritable(String clinicId) {
    final c = _clinics[clinicId];
    if (c == null) throw AppException.generic;
    if (c.status == ClinicStatus.pending) throw _notReady;
    if (c.status == ClinicStatus.suspended || c.status == ClinicStatus.cancelled) throw AppException.suspended;
  }

  static const _notReady = AppException('not-ready', 'This clinic is not open yet. Finish its setup with Create clinic.');

  /// D-76: pilot days chosen for clinics that are not open yet.
  final _pendingPilotDays = <String, int>{};

  /// New clinics that have not saved a password yet.
  final _passwordToChoose = <String>{};

  /// Demo "emails": a link's hash is `invite-<clinicId>` (a new clinic) or `reset-<clinicId>` (a forgotten password)
  /// and works once.
  final usedEmailLinks = <String>{};

  @override
  Future<void> openEmailLink(String type, String tokenHash) async {
    await _latency(300);
    final reset = tokenHash.startsWith('reset-');
    final id = tokenHash.startsWith('invite-') ? tokenHash.substring(7) : (reset ? tokenHash.substring(6) : null);
    if (id == null || clinicLogin(id) == null || !usedEmailLinks.add(tokenHash)) {
      throw const AppException('link-expired', 'This link has expired or was already used.');
    }
    if (reset) _passwordToChoose.add(id);
    clinicOpensInviteLink(id);
  }

  /// What opening the invite link does: the clinic is signed in, with no password chosen yet.
  void clinicOpensInviteLink(String clinicId) {
    _user = clinicLogin(clinicId);
    _notify();
  }

  /// What the clinic does by opening its invite link and choosing a password.
  void clinicSetsPassword(String clinicId, String password) {
    final login = clinicLogin(clinicId)!;
    _passwordSaved(clinicId);
    _passwords[login.email.toLowerCase()] = password;
    _passwordToChoose.remove(clinicId);
    _staff[login.uid] = clinicLogin(clinicId)!.copyWith(status: LoginStatus.active);
    _notify();
  }

  // ===================================================================
  // Auth
  // ===================================================================

  @override
  Stream<void> get changes => _changes.stream;

  @override
  UserAccount? get currentUser => _user;

  @override
  Future<UserAccount> signIn(String email, String password) async {
    await _latency(450);
    final key = email.trim().toLowerCase();
    if ((_failedLogins[key] ?? 0) >= 5) throw AppException.tooManyAttempts;
    final acc = _staff.values.where((s) => s.email.toLowerCase() == key).firstOrNull;
    // Invited accounts have no password yet; never reveal which part is wrong.
    if (acc == null || password != (_passwords[key] ?? demoPassword) || acc.status == LoginStatus.invited) {
      _failedLogins[key] = (_failedLogins[key] ?? 0) + 1;
      throw AppException.wrongLogin;
    }
    if (acc.status == LoginStatus.disabled) throw AppException.disabled;
    _failedLogins.remove(key);
    final updated = acc.copyWith(lastLoginAt: _now);
    _staff[acc.uid] = updated;
    _user = updated;
    _notify();
    return updated;
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _notify();
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    await _latency(400);
    final clean = email.trim().toLowerCase();
    final key = _staff.keys.where((k) => _staff[k]!.email.toLowerCase() == clean && _staff[k]!.clinicId != null).firstOrNull;
    if (key == null) return;
    final login = _staff[key]!;
    _staff[key] = login.withResetRequest(_now);
    _logClinic(login, 'asked for a password reset');
    _notify();
  }

  /// D-82: something a clinic did, also while signed out.
  void _logClinic(UserAccount login, String action) => _activity.insert(
        0,
        ActivityLog(
          id: _id('log'),
          clinicId: login.clinicId,
          actorName: login.name,
          actorRole: UserRole.clinic,
          action: action,
          target: login.email,
          at: _now,
        ),
      );

  /// A new password answers an open request.
  void _passwordSaved(String clinicId) {
    final login = clinicLogin(clinicId);
    if (login == null) return;
    final again = login.resetRequestedAt != null || !_passwordToChoose.contains(clinicId);
    final key = _staff.keys.firstWhere((k) => _staff[k]!.uid == login.uid);
    _staff[key] = _staff[key]!.withResetRequest(null);
    if (_user?.uid == login.uid) _user = _staff[key];
    _logClinic(login, again ? 'set a new password' : 'set its password');
  }

  // Demo: there are no invite / reset links.
  @override
  bool get needsNewPassword {
    final id = _user?.clinicId;
    return id != null && _passwordToChoose.contains(id);
  }

  @override
  bool get adminDataLoading => false;

  @override
  Future<void> setNewPassword(String password) async {
    await _latency(300);
    final user = _user;
    if (user?.clinicId == null) return;
    _passwords[user!.email.toLowerCase()] = password;
    _passwordSaved(user.clinicId!);
    _passwordToChoose.remove(user.clinicId);
    _notify();
  }

  // ===================================================================
  // Reads
  // ===================================================================

  @override
  ClinicAccount? clinic(String clinicId) => _clinics[clinicId];

  @override
  Map<String, DateTime> doctorAddedAt() => Map.unmodifiable(_addedAt);

  @override
  List<ClinicAccount> clinics() => _clinics.values.toList()..sort((a, b) => a.clinic.name.compareTo(b.clinic.name));

  @override
  List<Doctor> doctors(String clinicId, {bool includeInactive = false}) =>
      _doctors.values.where((d) => d.clinicId == clinicId && (includeInactive || d.active)).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  QueueDay queueDay(String clinicId, String doctorId, String date) =>
      _days['$doctorId|$date'] ?? QueueDay.empty(clinicId, doctorId, date);

  @override
  List<QueueToken> tokens(String clinicId, String date) =>
      [for (final id in _byClinicDate['$clinicId|$date'] ?? const <String>[]) _tokens[id]!];

  @override
  QueueToken? tokenById(String id) => _tokens[id];

  @override
  Patient? patient(String id) => _patients[id];

  @override
  CodeLookup findByCode(String clinicId, String code) {
    final parsed = TokenCode.parse(code);
    if (parsed == null) return const CodeLookup();
    final (:letter, :number) = parsed;
    final docs = doctors(clinicId, includeInactive: true);
    bool matches(QueueToken t) => t.number == number && (letter.isEmpty || t.token.tokenPrefix == letter);

    // BW-5: only today's tokens of this clinic.
    final today = tokens(clinicId, _today).where(matches).toList();
    if (letter.isEmpty && docs.length > 1 && today.length > 1) return CodeLookup(ambiguous: today);
    if (today.isNotEmpty) return CodeLookup(token: today.first);

    // Same code on another day: warn, so the receptionist can tell the patient.
    QueueToken? other;
    for (final t in _tokens.values) {
      if (t.token.clinicId != clinicId || !matches(t) || !t.status.isActive) continue;
      if (other == null || t.token.date.compareTo(other.token.date) > 0) other = t;
    }
    return CodeLookup(otherDate: other);
  }

  List<QueueToken> _patientTokens(String clinicId, String patientId) =>
      _tokens.values.where((t) => t.token.clinicId == clinicId && t.token.patientId == patientId).toList()
        ..sort((a, b) {
          final d = b.token.date.compareTo(a.token.date);
          return d != 0 ? d : b.number.compareTo(a.number);
        });

  @override
  ClinicPatient? clinicPatient(String clinicId, String patientId) {
    final p = _patients[patientId];
    if (p == null || !(_patientClinics[patientId]?.contains(clinicId) ?? false)) return null;
    return ClinicPatient(
      patient: p,
      visits: _patientTokens(clinicId, patientId),
      followUps: _followUps.values.where((f) => f.clinicId == clinicId && f.patientId == patientId).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate)),
    );
  }

  @override
  List<ClinicPatient> searchPatients(String clinicId, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    var local = digits;
    if (local.startsWith('92') && local.length > 10) local = local.substring(2);
    while (local.startsWith('0')) {
      local = local.substring(1);
    }
    final byPhone = local.length >= 3;
    final out = <ClinicPatient>[];
    for (final p in _patients.values) {
      if (p.status != PatientStatus.active) continue;
      if (!(_patientClinics[p.id]?.contains(clinicId) ?? false)) continue; // BW-6
      final hit = byPhone ? p.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(local) : p.nameLower.contains(q);
      if (hit) out.add(clinicPatient(clinicId, p.id)!);
    }
    out.sort((a, b) {
      final c = a.patient.phone.compareTo(b.patient.phone);
      return c != 0 ? c : a.patient.relation.index.compareTo(b.patient.relation.index);
    });
    return out.take(60).toList();
  }

  @override
  List<FollowUp> followUps(String clinicId) =>
      _followUps.values.where((f) => f.clinicId == clinicId).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

  @override
  UserAccount? clinicLogin(String clinicId) => _staff.values.where((s) => s.isClinic && s.clinicId == clinicId).firstOrNull;

  @override
  List<Invoice> invoices({String? clinicId}) =>
      _invoices.values.where((i) => clinicId == null || i.clinicId == clinicId).toList()
        ..sort((a, b) {
          final m = b.month.compareTo(a.month);
          return m != 0 ? m : a.clinicId.compareTo(b.clinicId);
        });

  @override
  List<ActivityLog> activity({String? clinicId}) =>
      _activity.where((a) => clinicId == null || a.clinicId == clinicId).toList();

  @override
  List<AdminNotification> adminNotifications() => List.unmodifiable(_notifications);

  @override
  Future<void> markClinicNotificationsRead(String clinicId) async {
    _requireAdmin();
    _notifications.replaceRange(0, _notifications.length, [
      for (final n in _notifications) n.clinicId == clinicId && n.unread ? n.copyWith(readAt: _now) : n,
    ]);
    _notify();
  }

  @override
  Future<void> markAllNotificationsRead() async {
    _requireAdmin();
    _notifications.replaceRange(0, _notifications.length, [for (final n in _notifications) n.unread ? n.copyWith(readAt: _now) : n]);
    _notify();
  }

  /// Tests: a notification arrives while the Super Admin is in the panel (the billing job does this in Supabase).
  void pushNotification(NotificationKind kind, String clinicId, String body) {
    _addNotification(kind, clinicId, body);
    _notify();
  }

  void _addNotification(NotificationKind kind, String clinicId, String body, {DateTime? at, bool read = false, DateTime? resolved}) {
    final name = _clinics[clinicId]?.clinic.name ?? '';
    final when = at ?? _now;
    _notifications
      ..add(AdminNotification(
          id: _id('nt'), kind: kind, clinicId: clinicId, clinicName: name, body: body, createdAt: when, readAt: read ? when : null, resolvedAt: resolved))
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  AdminSettings get settings => _settings;

  @override
  bool canUndoNext(String doctorId) {
    final u = _undo[doctorId];
    return u != null && _now.difference(u.at).inSeconds < 30;
  }

  // ===================================================================
  // Queue writes
  // ===================================================================

  void _put(QueueToken t) {
    _tokens[t.id] = t;
    final key = '${t.token.clinicId}|${t.token.date}';
    final list = _byClinicDate.putIfAbsent(key, () => []);
    if (!list.contains(t.id)) list.add(t.id);
  }

  QueueToken _event(QueueToken t, String action, {Token? token, DateTime? arrivedAt, String? note, String? cancelReason}) =>
      t.copyWith(
        token: token,
        arrivedAt: arrivedAt,
        cancelReason: cancelReason,
        history: [...t.history, TokenEvent(action, _actor, _now, note: note)],
      );

  /// Keeps the queue day in line with its tokens (activeNumbers, current).
  void _syncDay(String clinicId, String doctorId, String date) {
    final key = '$doctorId|$date';
    final day = _days[key] ?? QueueDay.empty(clinicId, doctorId, date);
    final list = tokens(clinicId, date).where((t) => t.token.doctorId == doctorId).toList();
    final called = list.where((t) => t.status == TokenStatus.called).firstOrNull;
    final active = list.where((t) => t.status.isWaiting).map((t) => t.number).toList()..sort();
    var last = day.lastTokenNumber;
    for (final t in list) {
      if (t.number > last) last = t.number;
    }
    _days[key] = day.copyWith(
      currentToken: called?.number ?? day.currentToken,
      activeNumbers: active,
      lastTokenNumber: last,
      bookedCount: list.where((t) => t.status != TokenStatus.cancelled).length,
      updatedAt: _now,
    );
  }

  @override
  Future<void> session(String clinicId, String doctorId, SessionAction action) async {
    _requireUser();
    _requireWritable(clinicId);
    await _latency();
    final day = queueDay(clinicId, doctorId, _today);
    final status = switch (action) {
      SessionAction.start => SessionStatus.running,
      SessionAction.pause => SessionStatus.paused,
      SessionAction.end => SessionStatus.ended,
      SessionAction.reopen => SessionStatus.running,
    };
    if (action == SessionAction.reopen) {
      // D-92: only an ended session; the patients that End marked No-show come back as Booked.
      if (day.sessionStatus != SessionStatus.ended) throw const AppException('bad-status', 'The session is not ended.');
      for (final t in tokens(clinicId, _today).where((t) => t.token.doctorId == doctorId && t.status == TokenStatus.noShow)) {
        if (t.history.isNotEmpty && t.history.last.action == 'No-show (session ended)') {
          _put(_event(t, 'Back in queue (session reopened)', token: t.token.copyWith(status: TokenStatus.booked)));
        }
      }
    }
    if (action == SessionAction.end) {
      // C-02: remaining Booked tokens become No-show.
      for (final t in tokens(clinicId, _today).where((t) => t.token.doctorId == doctorId && t.status == TokenStatus.booked)) {
        _put(_event(t, 'No-show (session ended)', token: t.token.copyWith(status: TokenStatus.noShow)));
      }
      final called = tokens(clinicId, _today).where((t) => t.token.doctorId == doctorId && t.status == TokenStatus.called);
      for (final t in called) {
        _put(_event(t, 'Completed', token: t.token.copyWith(status: TokenStatus.completed, completedAt: _now)));
      }
    }
    _days['$doctorId|$_today'] = day.copyWith(sessionStatus: status, updatedAt: _now);
    _syncDay(clinicId, doctorId, _today);
    _notify();
  }

  /// D-24 (same as functions/src/clinic/nextOrder.ts): a Skipped patient who
  /// checked in again goes first; otherwise the lowest number among Booked and Arrived.
  QueueToken? _nextCandidate(List<QueueToken> list) {
    final priority = list.where((t) => t.status == TokenStatus.arrived && _priorityAt.containsKey(t.id)).toList()
      ..sort((a, b) => _priorityAt[a.id]!.compareTo(_priorityAt[b.id]!));
    if (priority.isNotEmpty) return priority.first;
    final waiting = list.where((t) => t.status == TokenStatus.arrived || t.status == TokenStatus.booked).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    return waiting.firstOrNull;
  }

  /// tokenId → when a Skipped patient checked in again (D-24).
  final _priorityAt = <String, DateTime>{};

  @override
  (int, int) monthTokens({String? clinicId}) {
    final now = _now;
    var app = 0, walk = 0;
    for (final c in clinicId == null ? _clinics.keys.toList() : [clinicId]) {
      for (var d = 1; d <= now.day; d++) {
        for (final t in tokens(c, dayKey(DateTime(now.year, now.month, d)))) {
          if (t.status == TokenStatus.cancelled) continue;
          t.source == TokenSource.app ? app++ : walk++;
        }
      }
    }
    return (app, walk);
  }

  @override
  bool isLoadingPatient(String patientId) => false;

  @override
  Future<ClinicPatient?> loadClinicPatient(String clinicId, String patientId) async => clinicPatient(clinicId, patientId);

  @override
  Future<List<QueueToken>> loadTokens(String clinicId, String from, String to) async {
    final out = <QueueToken>[];
    for (var d = parseDayKey(from); !d.isAfter(parseDayKey(to)); d = d.add(const Duration(days: 1))) {
      out.addAll(tokens(clinicId, dayKey(d)));
    }
    return out;
  }

  @override
  Future<CalledInfo?> next(String clinicId, String doctorId, {String? callNotArrived}) async {
    _requireUser();
    _requireWritable(clinicId);
    final day = queueDay(clinicId, doctorId, _today);
    if (day.sessionStatus == SessionStatus.notStarted) throw const AppException('not-started', 'Start the session first.');
    if (day.sessionStatus == SessionStatus.paused) throw const AppException('paused', 'The session is paused. Resume it first.');
    if (day.sessionStatus == SessionStatus.ended) throw const AppException('ended', "Today's session has ended.");
    await _latency(120);

    final list = tokens(clinicId, _today).where((t) => t.token.doctorId == doctorId).toList();
    final current = list.where((t) => t.status == TokenStatus.called).firstOrNull;
    final candidate = _nextCandidate(list);
    if (current == null && candidate == null) throw const AppException('empty', 'No patients waiting.');
    if (candidate != null && candidate.status == TokenStatus.booked && candidate.id != callNotArrived) {
      throw NotArrived(candidate.id, candidate.label, candidate.token.patientSnapshot.name);
    }

    _undo[doctorId] = _UndoNext(_now, day, [?current, ?candidate]);
    if (current != null) {
      _put(_event(current, 'Completed', token: current.token.copyWith(status: TokenStatus.completed, completedAt: _now)));
    }
    QueueToken? called;
    if (candidate != null) {
      called = _event(candidate, 'Called (Next)', token: candidate.token.copyWith(status: TokenStatus.called, calledAt: _now));
      _put(called);
      _days['$doctorId|$_today'] = queueDay(clinicId, doctorId, _today).copyWith(currentToken: candidate.number);
    }
    _syncDay(clinicId, doctorId, _today);
    _notify();
    return called == null ? null : CalledInfo(called.label, called.token.patientSnapshot.name);
  }

  @override
  Future<void> undoNext(String doctorId) async {
    final u = _undo.remove(doctorId);
    if (u == null || _now.difference(u.at).inSeconds >= 30) throw const AppException('undo-expired', 'Undo is no longer available.');
    await _latency(120);
    for (final t in u.before) {
      _put(t.copyWith(history: [...t.history, TokenEvent('Undo last Next', _actor, _now)]));
    }
    _days['$doctorId|${u.day.date}'] = u.day.copyWith(updatedAt: _now);
    _syncDay(u.day.clinicId, doctorId, u.day.date);
    _notify();
  }

  @override
  Future<void> tokenAction(String tokenId, TokenAction action, {String? reason}) async {
    _requireUser();
    final t = _tokens[tokenId];
    if (t == null) throw AppException.generic;
    // D-68: a suspended clinic can still cancel.
    if (action != TokenAction.reprint && action != TokenAction.cancel) _requireWritable(t.token.clinicId);
    if (t.status == TokenStatus.completed && action != TokenAction.reprint) {
      throw const AppException('completed', 'A completed token cannot be changed.'); // BW-4
    }
    await _latency();
    final tk = t.token;
    switch (action) {
      case TokenAction.arrive:
        final fromSkip = t.status == TokenStatus.skipped;
        if (fromSkip) _priorityAt[t.id] = _now;
        _put(_event(t, fromSkip ? 'Arrived after skip · called next' : 'Arrived',
            token: tk.copyWith(status: TokenStatus.arrived, priorityAt: fromSkip ? _now : null), arrivedAt: _now));
      case TokenAction.callNow:
        // BW-3: only one Called token per doctor; the current one is completed.
        final current = tokens(tk.clinicId, tk.date).where((x) => x.token.doctorId == tk.doctorId && x.status == TokenStatus.called);
        for (final c in current) {
          if (c.id != t.id) _put(_event(c, 'Completed', token: c.token.copyWith(status: TokenStatus.completed, completedAt: _now)));
        }
        _put(_event(t, t.status == TokenStatus.skipped ? 'Recalled' : 'Called (out of order)',
            token: tk.copyWith(status: TokenStatus.called, calledAt: _now), arrivedAt: t.arrivedAt ?? _now));
        _days['${tk.doctorId}|${tk.date}'] = queueDay(tk.clinicId, tk.doctorId, tk.date).copyWith(currentToken: tk.number);
      case TokenAction.skip:
        _priorityAt.remove(t.id);
        _put(_event(t, 'Skipped', token: tk.copyWith(status: TokenStatus.skipped, clearPriorityAt: true)));
      case TokenAction.hold:
        _priorityAt.remove(t.id);
        _put(_event(t, 'On hold', token: tk.copyWith(status: TokenStatus.onHold, clearPriorityAt: true), note: reason));
      case TokenAction.backToQueue:
        final fromSkip = t.status == TokenStatus.skipped;
        if (fromSkip) _priorityAt[t.id] = _now;
        _put(_event(t, fromSkip ? 'Back to queue · called next' : 'Back to queue',
            token: tk.copyWith(status: TokenStatus.arrived, priorityAt: fromSkip ? _now : null), arrivedAt: t.arrivedAt ?? _now));
      case TokenAction.cancel:
        _put(_event(t, 'Cancelled',
            token: tk.copyWith(status: TokenStatus.cancelled, cancelledAt: _now, cancelledBy: 'clinic'),
            note: reason,
            cancelReason: reason));
      case TokenAction.noShow:
        _put(_event(t, 'Marked No-show', token: tk.copyWith(status: TokenStatus.noShow)));
      case TokenAction.reprint:
        _put(_event(t, 'Reprinted'));
    }
    _syncDay(tk.clinicId, tk.doctorId, tk.date);
    _notify();
  }

  @override
  PhoneLookup lookupPhone(String clinicId, String phone) {
    final now = pktNow();
    return PhoneLookup.done([
      for (final p in _patients.values)
        if (p.phone == phone && p.status == PatientStatus.active)
          PhoneProfile(
            id: p.id,
            name: p.name,
            relation: p.relation,
            gender: p.gender,
            age: p.age(now),
            atThisClinic: _patientClinics[p.id]?.contains(clinicId) ?? false,
            appAccount: p.ownerUid != null,
          ),
    ]);
  }

  @override
  Future<QueueToken> createWalkIn(String clinicId, String doctorId, {String? patientId, String? phone, NewPatient? newPatient}) async {
    _requireUser();
    _requireWritable(clinicId);
    final doctor = _doctors[doctorId];
    if (doctor == null) throw AppException.generic;
    final day = queueDay(clinicId, doctorId, _today);
    if (day.sessionStatus == SessionStatus.ended) throw const AppException('ended', "Today's session has ended for this doctor.");
    if (day.lastTokenNumber >= doctor.maxTokensPerDay) {
      throw AppException('tokens-full', 'All ${doctor.maxTokensPerDay} tokens for today are used.');
    }
    await _latency(250);

    Patient p;
    if (patientId != null) {
      p = _patients[patientId] ?? (throw AppException.generic);
    } else {
      final n = newPatient!;
      p = Patient(
        id: _id('p'),
        ownerUid: _patients.values.where((x) => x.phone == n.phone).map((x) => x.ownerUid).nonNulls.firstOrNull,
        phone: n.phone,
        name: n.name.trim(),
        birthYear: n.age == null ? null : _now.year - n.age!,
        gender: n.gender,
        relation: n.relation,
        createdAt: _now,
      );
      _patients[p.id] = p;
    }
    _patientClinics.putIfAbsent(p.id, () => {}).add(clinicId);

    // BW-2: one sequence per doctor per day, shared with app bookings.
    final number = day.lastTokenNumber + 1;
    _days['$doctorId|$_today'] = day.copyWith(lastTokenNumber: number);
    final token = QueueToken(
      token: Token(
        id: 't_${doctorId}_${_today}_$number',
        clinicId: clinicId,
        doctorId: doctorId,
        date: _today,
        number: number,
        tokenPrefix: doctor.tokenPrefix,
        patientId: p.id,
        patientSnapshot: PatientSnapshot.of(p),
        bookedByUserId: null,
        status: TokenStatus.arrived,
        createdAt: _now,
      ),
      source: TokenSource.walkIn,
      arrivedAt: _now,
      history: [TokenEvent('Walk-in created · Arrived', _actor, _now)],
    );
    _put(token);
    _syncDay(clinicId, doctorId, _today);
    _notify();
    return token;
  }

  @override
  Future<void> setFollowUp(String tokenId, String dueDate, {String? note}) async {
    _requireUser();
    final t = _tokens[tokenId] ?? (throw AppException.generic);
    _requireWritable(t.token.clinicId); // D-68
    await _latency();
    final existing = _followUps.values
        .where((f) => f.patientId == t.token.patientId && f.doctorId == t.token.doctorId && f.status == FollowUpStatus.pending)
        .firstOrNull;
    if (existing != null) _followUps.remove(existing.id);
    final f = FollowUp(
      id: _id('f'),
      ownerUid: _patients[t.token.patientId]?.ownerUid ?? '',
      patientId: t.token.patientId,
      clinicId: t.token.clinicId,
      doctorId: t.token.doctorId,
      dueDate: dueDate,
      note: (note?.trim().isEmpty ?? true) ? null : note!.trim(),
    );
    _followUps[f.id] = f;
    _put(_event(t, 'Follow-up set', note: Fmt0.day(dueDate)));
    _notify();
  }

  @override
  Future<void> updatePatient(String clinicId, String patientId, {required String name, int? birthYear, required Gender gender}) async {
    _requireUser();
    final p = _patients[patientId] ?? (throw AppException.generic);
    // D-40: app profiles are managed by the family in the app.
    if (p.ownerUid != null) throw const AppException('managed-by-app', 'This patient manages their details in the Asani app.');
    _requireWritable(clinicId); // D-68
    await _latency();
    _patients[patientId] = p.copyWith(name: name.trim(), birthYear: birthYear, gender: gender);
    _log(clinicId, 'edited patient details', name.trim());
    _notify();
  }

  /// D-52 (S-2), demo version: the same rules in memory (the real one is `link_walk_in_to_account`).
  @override
  Future<int> linkWalkInToAccount(String clinicId, String walkInId, {required String accountPhone, String? targetPatientId}) async {
    _requireUser();
    _requireWritable(clinicId); // D-68
    await _latency();
    final w = _patients[walkInId];
    if (w == null || w.status != PatientStatus.active) throw const AppException('not-found', 'Walk-in profile not found at this clinic.');
    if (w.ownerUid != null) throw const AppException('already-linked', 'This profile already belongs to an app account.');
    final account = _patients.values.where((p) => p.phone == accountPhone && p.ownerUid != null).firstOrNull;
    if (account == null) throw const AppException('no-account', 'No Asani app account uses this number.');
    final visits = _tokens.values.where((t) => t.token.patientId == walkInId).toList();
    if (targetPatientId != null) {
      final target = _patients[targetPatientId];
      if (target == null || target.ownerUid != account.ownerUid) throw const AppException('not-found', 'Family member not found on that account.');
      for (final t in visits) {
        _put(t.copyWith(token: Token.fromMap({...t.token.toMap(), 'patientId': targetPatientId})));
      }
      _patients[walkInId] = w.copyWith(status: PatientStatus.merged);
      _log(clinicId, 'linked walk-in to app account', '${w.name} → ${target.name} (${visits.length} visits moved)');
    } else {
      _patients[walkInId] = Patient.fromMap({
        ...w.toMap(),
        'ownerUid': account.ownerUid,
        'relation': w.relation == Relation.self ? Relation.other.name : w.relation.name,
      });
      _log(clinicId, 'linked walk-in to app account', '${w.name} → new family member (${visits.length} visits)');
    }
    _notify();
    return visits.length;
  }

  // ===================================================================
  // Clinic admin
  // ===================================================================

  @override
  Future<Doctor> saveDoctor(String clinicId, Doctor doctor, {bool isNew = false, String? pmdcNumber}) async {
    // D-19: the clinic manages its own doctors; the Super Admin only views.
    if (!_requireUser().role.canManageDoctors) throw AppException.notAllowed;
    _requireWritable(clinicId); // D-68
    await _latency();
    var d = doctor;
    if (isNew) {
      _requirePinUnlocked(clinicId); // D-41
      final c = _clinics[clinicId]!;
      final letter = c.nextDoctorLetter < _letters.length ? _letters[c.nextDoctorLetter] : 'Z${c.nextDoctorLetter}';
      _clinics[clinicId] = c.copyWith(nextDoctorLetter: c.nextDoctorLetter + 1);
      d = Doctor(
        id: _id('d'),
        clinicId: clinicId,
        name: doctor.name,
        speciality: doctor.speciality,
        qualification: doctor.qualification,
        tokenPrefix: letter, // BW-7: auto, never reused
        avgConsultMinutes: doctor.avgConsultMinutes,
        maxTokensPerDay: doctor.maxTokensPerDay,
        bookingWindowDays: doctor.bookingWindowDays,
        schedule: doctor.schedule,
        sortOrder: doctors(clinicId, includeInactive: true).length + 1,
      );
      _addedAt[d.id] = _now;
      _log(clinicId, 'added doctor', '${d.name} · ${d.specialityEnum.display}');
    } else {
      // Linking is the Super Admin's (D-32): an edit never changes the group.
      d = _copyDoctor(d, group: _doctors[d.id]?.doctorGroupId);
      _log(clinicId, 'updated doctor', d.name);
    }
    if (pmdcNumber != null && pmdcNumber.trim().isNotEmpty) {
      if (!isValidPmdc(pmdcNumber)) throw const AppException('invalid-pmdc', 'Not a valid PMDC number.');
      _pmdc[d.id] = normalisePmdc(pmdcNumber);
    }
    _doctors[d.id] = d;
    _suggestFor(d); // never blocks, never links (D-32)
    _syncDoctorCount(clinicId);
    _notify();
    return d;
  }

  @override
  bool hasPmdc(String doctorId) => _pmdc.containsKey(doctorId);

  // ---- D-32: same doctor at two clinics (mirrors saveDoctor's suggestion builder, docs/09 §1) ----

  String? _cityOf(Doctor d) => _clinics[d.clinicId]?.clinic.city;

  void _suggestFor(Doctor d) {
    for (final o in _doctors.values) {
      if (o.id == d.id || o.clinicId == d.clinicId || _cityOf(o) != _cityOf(d)) continue;
      final strong = _pmdc[d.id] != null && _pmdc[d.id] == _pmdc[o.id];
      final weak = doctorNameKey(o.name) == doctorNameKey(d.name) && o.specialityEnum == d.specialityEnum;
      if (!strong && !weak) continue;
      final id = LinkSuggestion.pairIdOf(d.id, o.id);
      final old = _suggestions[id];
      if (old != null && (old.status != LinkStatus.open || old.strength == LinkStrength.strong || !strong)) continue;
      final ids = [d.id, o.id]..sort();
      _suggestions[id] = LinkSuggestion(
        pairId: id,
        doctorIds: ids,
        clinicIds: [for (final x in ids) x == d.id ? d.clinicId : o.clinicId],
        strength: strong ? LinkStrength.strong : LinkStrength.weak,
        status: LinkStatus.open,
        createdAt: old?.createdAt ?? _now,
      );
    }
  }

  LinkSuggestion _decide(LinkSuggestion s, LinkStatus status) => LinkSuggestion(
        pairId: s.pairId,
        doctorIds: s.doctorIds,
        clinicIds: s.clinicIds,
        strength: s.strength,
        status: status,
        createdAt: s.createdAt,
      );

  void _requireAdmin() {
    if (_requireUser().role != UserRole.superAdmin) throw AppException.notAllowed;
  }

  String _pairLabel(LinkSuggestion s) =>
      s.doctorIds.map((id) => '${_doctors[id]?.name} (${_clinics[_doctors[id]?.clinicId]?.clinic.name})').join(' + ');

  @override
  List<LinkSuggestion> linkSuggestions() => [
        for (final s in _suggestions.values)
          LinkSuggestion(
            pairId: s.pairId,
            doctorIds: s.doctorIds,
            clinicIds: s.clinicIds,
            strength: s.strength,
            status: s.status,
            createdAt: s.createdAt,
            pmdcNumbers: [for (final id in s.doctorIds) _pmdc[id]],
          ),
      ]..sort((a, b) => a.strength != b.strength ? a.strength.index.compareTo(b.strength.index) : b.createdAt.compareTo(a.createdAt));

  @override
  Doctor? doctorById(String doctorId) => _doctors[doctorId];

  @override
  Future<void> linkDoctors(String pairId) async {
    _requireAdmin();
    final s = _suggestions[pairId] ?? (throw AppException.generic);
    if (s.status != LinkStatus.open) return;
    await _latency();
    final a = _doctors[s.doctorIds[0]]!, b = _doctors[s.doctorIds[1]]!;
    final group = a.doctorGroupId ?? b.doctorGroupId ?? 'g_$pairId';
    for (final x in [a, b]) {
      _doctors[x.id] = _copyDoctor(x, group: group);
    }
    _suggestions[pairId] = _decide(s, LinkStatus.linked);
    _log(null, 'linked doctors', _pairLabel(s));
    _notify();
  }

  @override
  Future<void> markNotSame(String pairId) async {
    _requireAdmin();
    final s = _suggestions[pairId] ?? (throw AppException.generic);
    await _latency();
    _suggestions[pairId] = _decide(s, LinkStatus.notSame);
    _log(null, 'marked doctors not the same', _pairLabel(s));
    _notify();
  }

  @override
  Future<void> unlinkDoctor(String doctorId) async {
    _requireAdmin();
    final d = _doctors[doctorId] ?? (throw AppException.generic);
    final group = d.doctorGroupId;
    if (group == null) return;
    await _latency();
    _doctors[doctorId] = _copyDoctor(d, group: null);
    final rest = _doctors.values.where((x) => x.doctorGroupId == group).toList();
    if (rest.length == 1) _doctors[rest.first.id] = _copyDoctor(rest.first, group: null);
    // D-33: Unlink counts as Not the same: never suggested again.
    for (final s in _suggestions.values.toList()) {
      if (s.doctorIds.contains(doctorId) && s.status == LinkStatus.linked) _suggestions[s.pairId] = _decide(s, LinkStatus.unlinked);
    }
    _log(null, 'unlinked doctor', '${d.name} (${_clinics[d.clinicId]?.clinic.name})');
    _notify();
  }

  void _syncDoctorCount(String clinicId) {
    final c = _clinics[clinicId];
    if (c == null) return;
    _clinics[clinicId] = c.copyWith(clinic: clinicWith(c.clinic, doctorCount: doctors(clinicId).length));
  }

  static const _keep = Object();

  Doctor _copyDoctor(Doctor d, {List<String>? onLeaveDates, bool? active, Object? group = _keep}) => Doctor(
        id: d.id,
        clinicId: d.clinicId,
        name: d.name,
        speciality: d.speciality,
        qualification: d.qualification,
        tokenPrefix: d.tokenPrefix,
        avgConsultMinutes: d.avgConsultMinutes,
        maxTokensPerDay: d.maxTokensPerDay,
        bookingWindowDays: d.bookingWindowDays,
        schedule: d.schedule,
        onLeaveDates: onLeaveDates ?? d.onLeaveDates,
        active: active ?? d.active,
        sortOrder: d.sortOrder,
        doctorGroupId: identical(group, _keep) ? d.doctorGroupId : group as String?,
        specialityFlagged: d.specialityFlagged,
      );

  @override
  Future<int> addLeave(String doctorId, String date) async {
    if (!_requireUser().role.canManageDoctors) throw AppException.notAllowed;
    final d = _doctors[doctorId] ?? (throw AppException.generic);
    _requireWritable(d.clinicId); // D-68
    await _latency();
    if (!d.onLeaveDates.contains(date)) {
      _doctors[doctorId] = _copyDoctor(d, onLeaveDates: [...d.onLeaveDates, date]..sort());
      _log(d.clinicId, 'added leave', '${d.name} · ${Fmt0.day(date)}');
    }
    _notify();
    return tokens(d.clinicId, date).where((t) => t.token.doctorId == doctorId && t.status.isActive).length;
  }

  @override
  Future<void> removeLeave(String doctorId, String date) async {
    if (!_requireUser().role.canManageDoctors) throw AppException.notAllowed;
    final d = _doctors[doctorId] ?? (throw AppException.generic);
    _requireWritable(d.clinicId); // D-68
    await _latency();
    _doctors[doctorId] = _copyDoctor(d, onLeaveDates: d.onLeaveDates.where((x) => x != date).toList());
    _log(d.clinicId, 'removed leave', '${d.name} · ${Fmt0.day(date)}');
    _notify();
  }

  @override
  Future<int> cancelTokensOn(String doctorId, String date, String reason) async {
    if (!_requireUser().role.canManageDoctors) throw AppException.notAllowed;
    final d = _doctors[doctorId] ?? (throw AppException.generic);
    await _latency(300);
    var n = 0;
    for (final t in tokens(d.clinicId, date).where((t) => t.token.doctorId == doctorId && t.status.isActive)) {
      _put(_event(t, 'Cancelled', token: t.token.copyWith(status: TokenStatus.cancelled, cancelledAt: _now, cancelledBy: 'clinic'), note: reason, cancelReason: reason));
      n++;
    }
    _syncDay(d.clinicId, doctorId, date);
    _log(d.clinicId, 'cancelled $n tokens', '${d.name} · ${Fmt0.day(date)}');
    _notify();
    return n;
  }

  @override
  Future<void> setDoctorActive(String doctorId, bool active) async {
    if (!_requireUser().role.canManageDoctors) throw AppException.notAllowed;
    final d = _doctors[doctorId] ?? (throw AppException.generic);
    _requireWritable(d.clinicId); // D-68
    if (!active) _requirePinUnlocked(d.clinicId); // D-41
    await _latency();
    _doctors[doctorId] = _copyDoctor(d, active: active);
    _syncDoctorCount(d.clinicId);
    _log(d.clinicId, active ? 'reactivated doctor' : 'deactivated doctor', d.name);
    _notify();
  }

  @override
  Future<void> changePassword(String current, String next) async {
    final u = _requireUser();
    final key = u.email.toLowerCase();
    if (current != (_passwords[key] ?? demoPassword)) throw const AppException('wrong-password', 'Current password is incorrect.');
    if (next.length < 8) throw const AppException('weak-password', 'The new password needs at least 8 characters.');
    await _latency(400);
    _passwords[key] = next;
    _staff[u.uid] = u.copyWith(passwordChangedAt: _now);
    _user = _staff[u.uid];
    _log(u.clinicId, 'changed clinic login password', u.email);
    _notify();
  }

  @override
  Future<void> resendClinicInvite(String clinicId) async {
    _requireUser();
    final s = clinicLogin(clinicId) ?? (throw AppException.generic);
    await _latency(300);
    _staff[s.uid] = s.copyWith(invitedAt: _now);
    _log(clinicId, 'resent clinic login invite', s.email);
    _notify();
  }

  @override
  Future<void> setClinicLoginStatus(String clinicId, LoginStatus status) async {
    final u = _requireUser();
    if (u.role != UserRole.superAdmin) throw AppException.notAllowed;
    final s = clinicLogin(clinicId) ?? (throw AppException.generic);
    await _latency();
    _staff[s.uid] = s.copyWith(status: status);
    _log(clinicId, status == LoginStatus.disabled ? 'disabled clinic login' : 'enabled clinic login', s.email);
    _notify();
  }

  @override
  Future<void> updateClinicSettings(String clinicId, {String? address, String? area, String? phone, PrintFormat? printFormat, String? name, GeoPoint? location, Map<String, DaySchedule?>? hours}) async {
    _requireUser();
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    _requireWritable(clinicId); // D-68
    if ((location ?? c.clinic.location) == null) throw _noLocation; // D-31, BW-12
    await _latency();
    _clinics[clinicId] = c.copyWith(
      clinic: clinicWith(c.clinic, address: address, area: area, phone: phone, name: name, location: location, hours: hours),
      printFormat: printFormat,
    );
    _log(clinicId, 'updated clinic settings', c.clinic.name);
    _notify();
  }

  // ---- Manager PIN (D-41): mirrors functions/src/clinic/pin.ts ----
  void _requirePinUnlocked(String clinicId) {
    final p = _pins[clinicId];
    if (p == null) return;
    if (p.unlockedUntil != null && _now.isBefore(p.unlockedUntil!)) return;
    throw const AppException('pin-required', 'Enter the manager PIN first.');
  }

  void _setPinFlag(String clinicId, bool on) {
    for (final e in _staff.entries.toList()) {
      if (e.value.clinicId == clinicId && e.value.isClinic) _staff[e.key] = e.value.copyWith(pinSet: on);
    }
    if (_user?.clinicId == clinicId && _user!.isClinic) _user = _user!.copyWith(pinSet: on);
  }

  void _checkPin(String clinicId, String pin) {
    final p = _pins[clinicId];
    if (p == null) return;
    if (p.lockedUntil != null && _now.isBefore(p.lockedUntil!)) {
      throw const AppException('pin-locked', 'Too many wrong PINs. Try again in 15 minutes.');
    }
    if (pin == p.pin) {
      _pins[clinicId] = (pin: p.pin, failed: 0, lockedUntil: null, unlockedUntil: _now.add(const Duration(minutes: 15)));
      return;
    }
    final failed = p.failed + 1;
    if (failed >= 5) {
      _pins[clinicId] = (pin: p.pin, failed: 0, lockedUntil: _now.add(const Duration(minutes: 15)), unlockedUntil: p.unlockedUntil);
      throw const AppException('pin-locked', 'Too many wrong PINs. Try again in 15 minutes.');
    }
    _pins[clinicId] = (pin: p.pin, failed: failed, lockedUntil: null, unlockedUntil: p.unlockedUntil);
    throw AppException('pin-wrong', 'Wrong PIN. ${5 - failed} tries left.');
  }

  @override
  Future<void> setPin(String pin, {String? currentPin}) async {
    final u = _requireUser();
    final clinicId = u.clinicId ?? (throw AppException.notAllowed);
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) throw const AppException('invalid-pin', 'The PIN must be 4 digits.');
    await _latency();
    final had = _pins.containsKey(clinicId);
    if (had) _checkPin(clinicId, currentPin ?? '');
    _pins[clinicId] = (pin: pin, failed: 0, lockedUntil: null, unlockedUntil: _now.add(const Duration(minutes: 15)));
    _setPinFlag(clinicId, true);
    _log(clinicId, had ? 'changed manager PIN' : 'set manager PIN', _clinics[clinicId]?.clinic.name ?? '');
    _notify();
  }

  @override
  Future<void> verifyPin(String pin) async {
    final clinicId = _requireUser().clinicId ?? (throw AppException.notAllowed);
    await _latency();
    try {
      _checkPin(clinicId, pin);
    } finally {
      _notify();
    }
  }

  @override
  Future<void> requestPinReset() async {
    final u = _requireUser();
    final clinicId = u.clinicId ?? (throw AppException.notAllowed);
    await _latency();
    if (!_pins.containsKey(clinicId)) throw const AppException('no-pin', 'No manager PIN is set yet.');
    final login = clinicLogin(clinicId)!;
    if (login.pinResetRequestedAt != null && _now.difference(login.pinResetRequestedAt!) < const Duration(minutes: 5)) return;
    for (final e in _staff.entries.toList()) {
      if (e.value.clinicId == clinicId && e.value.isClinic) _staff[e.key] = e.value.withPinResetRequest(_now);
    }
    if (_user?.clinicId == clinicId && _user!.isClinic) _user = _user!.withPinResetRequest(_now);
    _log(clinicId, 'asked to reset the manager PIN', login.email);
    _addNotification(NotificationKind.pinReset, clinicId, 'asked to reset the manager PIN. Phone the manager first.');
    _notify();
  }

  @override
  Future<void> resetClinicPin(String clinicId) async {
    _requireAdmin();
    await _latency();
    _pins.remove(clinicId);
    _setPinFlag(clinicId, false);
    _log(clinicId, 'reset manager PIN', _clinics[clinicId]?.clinic.name ?? '');
    _notifications.replaceRange(0, _notifications.length, [
      for (final n in _notifications)
        n.kind == NotificationKind.pinReset && n.clinicId == clinicId && n.resolvedAt == null ? n.copyWith(readAt: n.readAt ?? _now, resolvedAt: _now) : n,
    ]);
    _notify();
  }

  @override
  Future<void> logExport(String clinicId, String range) async {
    _requirePinUnlocked(clinicId);
    _log(clinicId, 'exported visits', range);
    _notify();
  }

  // ===================================================================
  // Super admin
  // ===================================================================

  static const _noLocation = AppException('no-location', 'Add the clinic location on the map.');

  @override
  Future<ClinicAccount> createClinic(NewClinicDraft draft) async {
    _requireUser();
    if (draft.location == null) throw _noLocation; // D-31, BW-12
    final email = draft.email.trim().toLowerCase();
    if (_staff.values.any((s) => s.email.toLowerCase() == email)) {
      throw const AppException('email-taken', 'An account with this email already exists.');
    }
    await _latency(600);
    final id = _id('c');
    final clinic = ClinicAccount(
      clinic: Clinic(
        id: id,
        name: draft.name.trim(),
        area: draft.area.trim(),
        city: draft.city.trim(),
        address: draft.address.trim(),
        phone: draft.phone.trim(),
        location: draft.location,
        status: ClinicStatus.pending,
        doctorCount: 0,
      ),
      email: email,
      ownerName: draft.ownerName.trim(),
      ownerPhone: draft.ownerPhone.trim(),
      plan: Plan.pilot,
      planAfterPilot: draft.planAfterPilot,
      monthlyFee: draft.monthlyFee,
      billingDay: draft.billingDay,
      printFormat: draft.printFormat,
      createdAt: _now,
    );
    _clinics[id] = clinic;
    _pendingPilotDays[id] = draft.pilotDays;
    _passwordToChoose.add(id);
    _log(id, 'started clinic setup', clinic.clinic.name);
    _staff['u_${id}_main'] = UserAccount(
      uid: 'u_${id}_main',
      name: draft.ownerName.trim(),
      email: email,
      role: UserRole.clinic,
      clinicId: id,
      status: LoginStatus.invited,
      createdAt: _now,
      invitedAt: _now,
    );
    _log(id, 'invited clinic login', '${draft.ownerName.trim()} <$email>');
    _notify();
    return _clinics[id]!;
  }

  @override
  Future<bool> emailInUse(String email) async {
    final clean = email.trim().toLowerCase();
    return _staff.values.any((s) => s.email.toLowerCase() == clean);
  }

  @override
  Future<ClinicSetup> clinicSetup(String clinicId) async {
    _requireUser();
    final login = clinicLogin(clinicId) ?? (throw AppException.generic);
    final set = _passwords.containsKey(login.email.toLowerCase()) || login.status == LoginStatus.active;
    return ClinicSetup(email: login.email, linkOpened: set, passwordSet: set, disabled: login.status == LoginStatus.disabled);
  }

  @override
  Future<void> activateClinic(String clinicId) async {
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    final setup = await clinicSetup(clinicId);
    if (c.status != ClinicStatus.pending) return;
    if (!setup.passwordSet) {
      throw const AppException('password-not-set',
          'The clinic has not set its password yet. Ask them to open the link in the invite email, or send it again.');
    }
    if (setup.disabled) throw const AppException('login-disabled', 'The clinic login is disabled. Enable it first.');
    _clinics[clinicId] = c.copyWith(
        clinic: clinicWith(c.clinic, status: ClinicStatus.pilot),
        pilotEndsAt: _now.add(Duration(days: _pendingPilotDays.remove(clinicId) ?? 30)));
    _log(clinicId, 'created clinic', c.clinic.name);
    _notify();
  }

  @override
  Future<void> updateClinicDetails(String clinicId, NewClinicDraft details) async {
    _requireUser();
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    if (details.location == null) throw _noLocation;
    if ([details.name, details.area, details.city, details.address, details.phone, details.ownerName, details.ownerPhone]
        .any((v) => v.trim().isEmpty)) {
      throw const AppException('invalid-argument', 'Fill in every field.');
    }
    await _latency();
    _clinics[clinicId] = c.copyWith(
      clinic: clinicWith(c.clinic,
          name: details.name.trim(),
          area: details.area.trim(),
          city: details.city.trim(),
          address: details.address.trim(),
          phone: details.phone.trim(),
          location: details.location),
      printFormat: details.printFormat,
      ownerName: details.ownerName.trim(),
      ownerPhone: details.ownerPhone.trim(),
      billingDay: details.billingDay,
    );
    _log(clinicId, 'edited clinic details', details.name.trim());
    _notify();
  }

  @override
  Future<void> changeClinicEmail(String clinicId, String email) async {
    _requireUser();
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    final login = clinicLogin(clinicId) ?? (throw AppException.generic);
    final clean = email.trim().toLowerCase();
    if (clean == login.email.toLowerCase()) return;
    if (_staff.values.any((s) => s.email.toLowerCase() == clean)) {
      throw const AppException('email-taken', 'An account with this email already exists.');
    }
    await _latency();
    _staff.remove(login.uid);
    _passwords.remove(login.email.toLowerCase());
    _staff['${login.uid}_$clean'] = UserAccount(
      uid: '${login.uid}_$clean',
      name: login.name,
      email: clean,
      role: UserRole.clinic,
      clinicId: clinicId,
      status: LoginStatus.invited,
      createdAt: _now,
      invitedAt: _now,
    );
    _clinics[clinicId] = c.copyWith(email: clean);
    _log(clinicId, 'changed clinic login email', clean);
    _notify();
  }

  @override
  Future<void> setClinicStatus(String clinicId, ClinicStatus status, {String? reason}) async {
    _requireUser();
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    if (c.status == ClinicStatus.pending) throw _notReady;
    await _latency();
    _clinics[clinicId] = c.copyWith(clinic: clinicWith(c.clinic, status: status));
    final verb = switch (status) {
      ClinicStatus.suspended => 'suspended clinic',
      ClinicStatus.cancelled => 'cancelled clinic',
      _ => 'reactivated clinic',
    };
    _log(clinicId, verb, reason == null ? c.clinic.name : '${c.clinic.name} · $reason');
    _notify();
  }

  @override
  Future<void> changePlan(String clinicId, {Plan? plan, int? monthlyFee}) async {
    _requireUser();
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    await _latency();
    _clinics[clinicId] = c.copyWith(plan: plan, monthlyFee: monthlyFee);
    _log(clinicId, 'changed plan', '${(plan ?? c.plan).label} · ${monthlyFee ?? c.monthlyFee}');
    _notify();
  }

  @override
  Future<void> extendPilot(String clinicId, int days) async {
    _requireUser();
    final c = _clinics[clinicId] ?? (throw AppException.generic);
    await _latency();
    final base = c.pilotEndsAt != null && c.pilotEndsAt!.isAfter(_now) ? c.pilotEndsAt! : _now;
    _clinics[clinicId] = c.copyWith(pilotEndsAt: base.add(Duration(days: days)), clinic: clinicWith(c.clinic, status: ClinicStatus.pilot));
    _log(clinicId, 'extended pilot by $days days', c.clinic.name);
    _notify();
  }

  @override
  Future<void> recordPayment(String invoiceId, Payment payment) async {
    _requireUser();
    final inv = _invoices[invoiceId] ?? (throw AppException.generic);
    await _latency(300);
    _invoices[invoiceId] = inv.copyWith(status: InvoiceStatus.paid, payment: payment);
    final c = _clinics[inv.clinicId]!;
    // A-05: paid until +1 month, clinic Active.
    final from = c.paidUntil != null && c.paidUntil!.isAfter(_now) ? c.paidUntil! : _now;
    final stillOpen = _invoices.values.any((i) => i.clinicId == inv.clinicId && i.isOpen && i.dueDate.isBefore(_now));
    _clinics[inv.clinicId] = c.copyWith(
      paidUntil: DateTime(from.year, from.month + 1, from.day),
      clinic: clinicWith(c.clinic, status: stillOpen ? c.status : ClinicStatus.active),
      plan: c.plan == Plan.pilot ? c.planAfterPilot : null,
    );
    _log(inv.clinicId, 'recorded payment', '${inv.month} · Rs ${payment.amount} · ${payment.method.label}');
    _notify();
  }

  @override
  Future<void> waiveInvoice(String invoiceId, String reason) async {
    _requireUser();
    final inv = _invoices[invoiceId] ?? (throw AppException.generic);
    await _latency();
    _invoices[invoiceId] = inv.copyWith(status: InvoiceStatus.waived, waiveReason: reason);
    _log(inv.clinicId, 'waived invoice', '${inv.month} · $reason');
    _notify();
  }

  @override
  Future<void> giveExtension(String invoiceId, DateTime newDueDate) async {
    _requireUser();
    final inv = _invoices[invoiceId] ?? (throw AppException.generic);
    await _latency();
    _invoices[invoiceId] = inv.copyWith(status: InvoiceStatus.unpaid, dueDate: newDueDate);
    final c = _clinics[inv.clinicId]!;
    if (c.status == ClinicStatus.grace || c.status == ClinicStatus.suspended) {
      _clinics[inv.clinicId] = c.copyWith(clinic: clinicWith(c.clinic, status: ClinicStatus.active));
    }
    _log(inv.clinicId, 'gave payment extension', '${inv.month} · due ${Fmt0.date(newDueDate)}');
    _notify();
  }

  @override
  Future<void> saveSettings(AdminSettings settings) async {
    _requireUser();
    await _latency();
    _settings = settings;
    _log(null, 'updated admin settings', 'Plans & billing');
    _notify();
  }

  // ===================================================================
  // Live simulation: a patient books from the app now and then.
  // ===================================================================

  void _simulateAppBooking() {
    final running = _doctors.values.where((d) {
      if (d.clinicId != 'c_alshifa' || !d.active) return false;
      return queueDay(d.clinicId, d.id, _today).sessionStatus == SessionStatus.running;
    }).toList();
    if (running.isEmpty) return;
    final d = running[_rnd.nextInt(running.length)];
    final day = queueDay(d.clinicId, d.id, _today);
    if (day.lastTokenNumber >= d.maxTokensPerDay) return;
    final pool = _patients.values.where((p) => p.ownerUid != null).toList();
    final p = pool[_rnd.nextInt(pool.length)];
    final busy = tokens(d.clinicId, _today).any((t) => t.token.patientId == p.id && t.token.doctorId == d.id && t.status.isActive);
    if (busy) return;
    _addToken(d, _today, day.lastTokenNumber + 1, p, TokenSource.app, TokenStatus.booked, _now);
    _patientClinics.putIfAbsent(p.id, () => {}).add(d.clinicId);
    _syncDay(d.clinicId, d.id, _today);
    _notify();
  }

  // ===================================================================
  // Seed
  // ===================================================================

  QueueToken _addToken(Doctor d, String date, int number, Patient p, TokenSource source, TokenStatus status, DateTime createdAt,
      {DateTime? arrivedAt, DateTime? calledAt, DateTime? completedAt}) {
    final events = <TokenEvent>[
      TokenEvent(source == TokenSource.app ? 'Booked in app' : 'Walk-in created', source == TokenSource.app ? p.name : 'Reception', createdAt),
      if (arrivedAt != null && source == TokenSource.app) TokenEvent('Arrived', 'Reception', arrivedAt),
      if (calledAt != null) TokenEvent('Called', 'Reception', calledAt),
      if (completedAt != null) TokenEvent('Completed', 'Reception', completedAt),
    ];
    final t = QueueToken(
      token: Token(
        id: 't_${d.id}_${date}_$number',
        clinicId: d.clinicId,
        doctorId: d.id,
        date: date,
        number: number,
        tokenPrefix: d.tokenPrefix,
        patientId: p.id,
        patientSnapshot: PatientSnapshot.of(p),
        bookedByUserId: source == TokenSource.app ? p.ownerUid : null,
        status: status,
        createdAt: createdAt,
        calledAt: calledAt,
        completedAt: completedAt,
        cancelledAt: status == TokenStatus.cancelled ? createdAt.add(const Duration(minutes: 40)) : null,
        cancelledBy: status == TokenStatus.cancelled ? 'patient' : null,
      ),
      source: source,
      arrivedAt: arrivedAt,
      history: events,
    );
    _put(t);
    _patientClinics.putIfAbsent(p.id, () => {}).add(d.clinicId);
    final key = '${d.id}|$date';
    final day = _days[key] ?? QueueDay.empty(d.clinicId, d.id, date);
    if (number > day.lastTokenNumber) _days[key] = day.copyWith(lastTokenNumber: number);
    return t;
  }

  void _seed() {
    final now = _now;
    final today = dayKey(now);
    DateTime at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day).add(Duration(minutes: minutes));
    String hm(int m) => minutesToHhmm(m.clamp(0, 23 * 60 + 59));

    final runningNow = DaySchedule(hm((now.hour - 2) * 60), hm((now.hour + 3) * 60));
    final laterToday = DaySchedule(hm((now.hour + 1) * 60), hm((now.hour + 4) * 60));
    Map<String, DaySchedule?> week(DaySchedule normal, {DaySchedule? today, Set<String> off = const {'sun'}}) => {
          for (final k in weekdayKeys) k: k == weekdayKey(now) && today != null ? today : (off.contains(k) ? null : normal),
        };
    const evening = DaySchedule('17:00', '21:00');

    // ---- Clinics ----
    ClinicAccount acc(Clinic c, String email, String owner, String phone,
            {Plan plan = Plan.basic, int fee = 3000, int paidMonths = 0, int pilotDaysLeft = 0, int ageDays = 120, int letters = 1}) =>
        ClinicAccount(
          clinic: c,
          email: email,
          ownerName: owner,
          ownerPhone: phone,
          plan: plan,
          monthlyFee: fee,
          paidUntil: paidMonths == 0 ? null : DateTime(now.year, now.month + paidMonths, 1),
          pilotEndsAt: plan == Plan.pilot ? now.add(Duration(days: pilotDaysLeft)) : now.subtract(Duration(days: ageDays - 30)),
          createdAt: now.subtract(Duration(days: ageDays)),
          nextDoctorLetter: letters,
        );
    final list = [
      acc(const Clinic(id: 'c_alshifa', name: 'Al-Shifa Clinic', area: 'Johar Town', city: 'Lahore', address: 'Main Boulevard, Johar Town', phone: '042-1234567', location: GeoPoint(31.4697, 74.2728), status: ClinicStatus.active, doctorCount: 3),
          'clinic@alshifa.pk', 'Dr. Tariq Mehmood', '+923004567890', paidMonths: 1, letters: 3, ageDays: 150),
      acc(const Clinic(id: 'c_citycare', name: 'City Care Clinic', area: 'Gulberg', city: 'Lahore', address: 'MM Alam Road, Gulberg III', phone: '042-3576543', location: GeoPoint(31.5102, 74.3511), status: ClinicStatus.pilot, doctorCount: 2),
          'clinic@citycare.pk', 'Nasir Ali', '+923214567812', plan: Plan.pilot, pilotDaysLeft: 12, ageDays: 18, letters: 2),
      acc(const Clinic(id: 'c_modeltown', name: 'Model Town Medical', area: 'Model Town', city: 'Lahore', address: 'Link Road, Model Town', phone: '042-3588812', location: GeoPoint(31.4835, 74.3239), status: ClinicStatus.grace, doctorCount: 1),
          'clinic@modeltownmedical.pk', 'Dr. Usman Tariq', '+923335551234', ageDays: 100),
      acc(const Clinic(id: 'c_dha', name: 'DHA Family Clinic', area: 'DHA Phase 5', city: 'Lahore', address: 'Sector C, DHA Phase 5', phone: '042-3712990', location: GeoPoint(31.4625, 74.4086), status: ClinicStatus.active, doctorCount: 2),
          'clinic@dhafamily.pk', 'Mrs. Rubina Shah', '+923008889911', plan: Plan.premium, fee: 5000, paidMonths: 1, letters: 3, ageDays: 95),
      acc(const Clinic(id: 'c_rehman', name: 'Rehman Clinic', area: 'Iqbal Town', city: 'Lahore', address: 'Moon Market, Iqbal Town', phone: '042-3781100', location: GeoPoint(31.489, 74.301), status: ClinicStatus.suspended, doctorCount: 1),
          'clinic@rehmanclinic.pk', 'Dr. Abdul Rehman', '+923451112233', ageDays: 110),
      acc(const Clinic(id: 'c_clifton', name: 'Clifton Care Clinic', area: 'Clifton', city: 'Karachi', address: 'Block 5, Clifton', phone: '021-35871234', location: GeoPoint(24.8138, 67.03), status: ClinicStatus.pilot, doctorCount: 1),
          'clinic@cliftoncare.pk', 'Zara Hussain', '+923009998877', plan: Plan.pilot, pilotDaysLeft: 25, ageDays: 5),
    ];
    for (final c in list) {
      _clinics[c.id] = c;
    }

    // ---- Doctors ----
    final docs = [
      Doctor(id: 'd_ayesha', clinicId: 'c_alshifa', name: 'Dr. Ayesha Malik', speciality: 'General Physician', qualification: 'MBBS, FCPS', tokenPrefix: 'A', maxTokensPerDay: 40, schedule: week(evening, today: runningNow), sortOrder: 1),
      Doctor(id: 'd_kamran', clinicId: 'c_alshifa', name: 'Dr. Kamran Ahmed', speciality: 'Child Specialist', qualification: 'MBBS, DCH', tokenPrefix: 'B', schedule: week(const DaySchedule('10:00', '14:00'), today: runningNow), onLeaveDates: [dayKey(now.add(const Duration(days: 3)))], sortOrder: 2),
      Doctor(id: 'd_sana', clinicId: 'c_alshifa', name: 'Dr. Sana Riaz', speciality: 'Gynecologist', qualification: 'MBBS, FCPS', tokenPrefix: 'C', avgConsultMinutes: 15, maxTokensPerDay: 30, schedule: week(const DaySchedule('18:00', '21:00'), today: laterToday), sortOrder: 3),
      Doctor(id: 'd_imran', clinicId: 'c_citycare', name: 'Dr. Imran Qureshi', speciality: 'General Physician', tokenPrefix: 'A', schedule: week(const DaySchedule('16:00', '22:00'), today: runningNow), sortOrder: 1),
      Doctor(id: 'd_farah', clinicId: 'c_citycare', name: 'Dr. Farah Naz', speciality: 'Dermatologist', tokenPrefix: 'B', avgConsultMinutes: 12, schedule: week(const DaySchedule('11:00', '15:00')), sortOrder: 2),
      Doctor(id: 'd_usman', clinicId: 'c_modeltown', name: 'Dr. Usman Tariq', speciality: 'ENT Specialist', tokenPrefix: 'A', schedule: week(const DaySchedule('16:00', '20:00'), off: {'sat', 'sun'}), sortOrder: 1),
      Doctor(id: 'd_hina', clinicId: 'c_dha', name: 'Dr. Hina Shah', speciality: 'Pediatrician', tokenPrefix: 'A', schedule: week(const DaySchedule('09:00', '13:00'), off: {}), sortOrder: 1),
      Doctor(id: 'd_bilal', clinicId: 'c_dha', name: 'Dr. Bilal Ahmed', speciality: 'General Physician', tokenPrefix: 'B', schedule: week(evening, today: runningNow), sortOrder: 2),
      Doctor(id: 'd_nida', clinicId: 'c_dha', name: 'Dr. Nida Farooq', speciality: 'Dermatologist', qualification: 'MBBS, FCPS', tokenPrefix: 'C', avgConsultMinutes: 12, schedule: week(const DaySchedule('11:00', '14:00'), off: {'fri', 'sun'}), sortOrder: 3),
      Doctor(id: 'd_rehman', clinicId: 'c_rehman', name: 'Dr. Abdul Rehman', speciality: 'General Physician', tokenPrefix: 'A', schedule: week(evening), sortOrder: 1),
      // D-32 demo: the same Dr. Ayesha at DHA (same PMDC: strong) and Dr. Imran at Model Town (same name: weak).
      Doctor(id: 'd_ayesha_dha', clinicId: 'c_dha', name: 'Dr. Ayesha Malik', speciality: 'generalPhysician', qualification: 'MBBS, FCPS', tokenPrefix: 'D', schedule: week(const DaySchedule('10:00', '13:00')), sortOrder: 4),
      Doctor(id: 'd_imran_mt', clinicId: 'c_modeltown', name: 'Dr. Imran Qureshi', speciality: 'generalPhysician', tokenPrefix: 'B', schedule: week(const DaySchedule('09:00', '12:00')), sortOrder: 2),
      Doctor(id: 'd_zara', clinicId: 'c_clifton', name: 'Dr. Zara Hussain', speciality: 'General Physician', tokenPrefix: 'A', schedule: week(evening, today: runningNow), sortOrder: 1),
    ];
    for (final d in docs) {
      _doctors[d.id] = d;
      _addedAt[d.id] = _clinics[d.clinicId]!.createdAt;
    }
    for (final c in _clinics.values.toList()) {
      final used = docs.where((d) => d.clinicId == c.clinic.id).map((d) => _letters.indexOf(d.tokenPrefix) + 1);
      if (used.isNotEmpty) _clinics[c.clinic.id] = c.copyWith(nextDoctorLetter: used.reduce(max));
    }
    _pmdc['d_ayesha'] = '12345-P';
    _pmdc['d_ayesha_dha'] = '12345-P';
    for (final d in docs) {
      _suggestFor(d);
    }

    // ---- Patients (families on one phone) ----
    const first = ['Ali', 'Fatima', 'Ahmed', 'Ayesha', 'Hassan', 'Zainab', 'Usman', 'Maryam', 'Bilal', 'Hira', 'Umar', 'Sana', 'Hamza', 'Iqra', 'Saad', 'Mehwish', 'Faisal', 'Rabia', 'Imran', 'Nadia', 'Kashif', 'Amna', 'Tariq', 'Saima', 'Waqas', 'Noor', 'Asad', 'Khadija', 'Junaid', 'Sadia'];
    const last = ['Khan', 'Ahmed', 'Malik', 'Butt', 'Sheikh', 'Chaudhry', 'Raza', 'Hussain', 'Iqbal', 'Qureshi', 'Mirza', 'Javed'];
    final families = <List<Patient>>[];
    for (var f = 0; f < 70; f++) {
      final phone = '+923${(_rnd.nextInt(5)).toString()}${(10000000 + _rnd.nextInt(89999999)).toString().padLeft(8, '0')}';
      final surname = last[_rnd.nextInt(last.length)];
      final owner = f % 6 == 5 ? null : 'uid_$f'; // some families only visit as walk-ins
      final size = 1 + _rnd.nextInt(3);
      final fam = <Patient>[];
      for (var i = 0; i < size; i++) {
        final relation = i == 0 ? Relation.self : [Relation.mother, Relation.son, Relation.daughter, Relation.spouse, Relation.father][_rnd.nextInt(5)];
        final g = switch (relation) {
          Relation.mother || Relation.daughter => Gender.female,
          Relation.father || Relation.son => Gender.male,
          _ => _rnd.nextBool() ? Gender.male : Gender.female,
        };
        final age = switch (relation) {
          Relation.son || Relation.daughter => 2 + _rnd.nextInt(14),
          Relation.mother || Relation.father => 50 + _rnd.nextInt(25),
          _ => 20 + _rnd.nextInt(30),
        };
        final p = Patient(
          id: 'p_${f}_$i',
          ownerUid: owner,
          phone: phone,
          name: '${first[_rnd.nextInt(first.length)]} $surname',
          birthYear: now.year - age,
          gender: g,
          relation: relation,
          createdAt: now.subtract(Duration(days: 200 - f)),
        );
        _patients[p.id] = p;
        fam.add(p);
      }
      families.add(fam);
    }
    final all = _patients.values.toList();
    Patient pick() => all[_rnd.nextInt(all.length)];

    // ---- 30 days of history for every doctor ----
    for (final d in docs) {
      if (d.id == 'd_nida') continue; // added by the clinic today: no history yet
      final busy = d.clinicId == 'c_alshifa' ? 16 : 7;
      for (var back = 30; back >= 1; back--) {
        final date = now.subtract(Duration(days: back));
        final s = d.scheduleOn(date);
        if (s == null || _clinics[d.clinicId]!.createdAt.isAfter(date)) continue;
        final n = busy ~/ 2 + _rnd.nextInt(busy);
        final key = dayKey(date);
        for (var i = 1; i <= n; i++) {
          final p = pick();
          final walkIn = _rnd.nextInt(10) < 4;
          final roll = _rnd.nextInt(20);
          final status = roll == 0 ? TokenStatus.cancelled : (roll == 1 ? TokenStatus.noShow : TokenStatus.completed);
          final arrive = at(date, s.startMinutes + (i - 1) * d.avgConsultMinutes ~/ 2 + _rnd.nextInt(10));
          final created = walkIn ? arrive : arrive.subtract(Duration(minutes: 30 + _rnd.nextInt(600)));
          final called = status == TokenStatus.completed ? arrive.add(Duration(minutes: 8 + _rnd.nextInt(35))) : null;
          _addToken(d, key, i, p, walkIn ? TokenSource.walkIn : TokenSource.app, status, created,
              arrivedAt: status == TokenStatus.completed ? arrive : null,
              calledAt: called,
              completedAt: called?.add(Duration(minutes: d.avgConsultMinutes)));
        }
        _days['${d.id}|$key'] = queueDay(d.clinicId, d.id, key).copyWith(sessionStatus: SessionStatus.ended);
        _syncDay(d.clinicId, d.id, key);
      }
    }

    // ---- Today ----
    void today0(Doctor d, SessionStatus session, {int done = 0, bool called = false, int waiting = 0}) {
      final s = d.scheduleOn(now) ?? runningNow;
      final start = at(now, s.startMinutes);
      var number = 0;
      for (var i = 0; i < done; i++) {
        number++;
        final arrive = start.add(Duration(minutes: i * 6));
        final c = arrive.add(Duration(minutes: 10 + _rnd.nextInt(20)));
        _addToken(d, today, number, pick(), _rnd.nextBool() ? TokenSource.app : TokenSource.walkIn, TokenStatus.completed,
            arrive.subtract(const Duration(hours: 3)), arrivedAt: arrive, calledAt: c, completedAt: c.add(Duration(minutes: d.avgConsultMinutes)));
      }
      if (called) {
        number++;
        _addToken(d, today, number, pick(), TokenSource.app, TokenStatus.called, now.subtract(const Duration(hours: 4)),
            arrivedAt: now.subtract(const Duration(minutes: 35)), calledAt: now.subtract(const Duration(minutes: 4)));
      }
      for (var i = 0; i < waiting; i++) {
        number++;
        final r = i % 7;
        final walk = session != SessionStatus.notStarted && (r == 2 || r == 5);
        final status = session == SessionStatus.notStarted
            ? TokenStatus.booked
            : switch (r) {
          0 || 2 => TokenStatus.arrived,
          1 => TokenStatus.booked,
          3 => i == 3 ? TokenStatus.skipped : TokenStatus.booked,
          4 => i == 4 ? TokenStatus.onHold : TokenStatus.booked,
          _ => walk ? TokenStatus.arrived : TokenStatus.booked,
        };
        final arrived = status == TokenStatus.booked ? null : now.subtract(Duration(minutes: 30 - i));
        _addToken(d, today, number, pick(), walk ? TokenSource.walkIn : TokenSource.app, status,
            walk ? (arrived ?? now) : now.subtract(Duration(hours: 6, minutes: i * 9)), arrivedAt: arrived);
      }
      _days['${d.id}|$today'] = queueDay(d.clinicId, d.id, today).copyWith(sessionStatus: session);
      _syncDay(d.clinicId, d.id, today);
    }

    today0(_doctors['d_ayesha']!, SessionStatus.running, done: 6, called: true, waiting: 11);
    today0(_doctors['d_kamran']!, SessionStatus.paused, done: 3, called: true, waiting: 4);
    today0(_doctors['d_sana']!, SessionStatus.notStarted, waiting: 6);
    today0(_doctors['d_imran']!, SessionStatus.running, done: 2, called: true, waiting: 5);
    today0(_doctors['d_bilal']!, SessionStatus.running, done: 1, called: true, waiting: 3);
    today0(_doctors['d_zara']!, SessionStatus.running, done: 4, called: true, waiting: 4);

    // A booking for another date (check-in warning "token for another date").
    final tomorrow = dayKey(now.add(const Duration(days: 1)));
    _addToken(_doctors['d_ayesha']!, tomorrow, 1, families[0][0], TokenSource.app, TokenStatus.booked, now.subtract(const Duration(hours: 1)));
    _addToken(_doctors['d_ayesha']!, tomorrow, 2, families[1][0], TokenSource.app, TokenStatus.booked, now.subtract(const Duration(minutes: 30)));
    _syncDay('c_alshifa', 'd_ayesha', tomorrow);
    // Kamran's leave in 3 days already has bookings (leave warning demo).
    final leaveDay = dayKey(now.add(const Duration(days: 3)));
    _addToken(_doctors['d_kamran']!, leaveDay, 1, families[2][0], TokenSource.app, TokenStatus.booked, now);
    _syncDay('c_alshifa', 'd_kamran', leaveDay);

    // ---- Follow-ups (C-09) ----
    final completed = _tokens.values.where((t) => t.token.clinicId == 'c_alshifa' && t.status == TokenStatus.completed).toList();
    const notes = ['Review', 'Bring reports', 'BP check', 'Blood test review', null];
    for (var i = 0; i < 24 && i < completed.length; i++) {
      final t = completed[(i * 37) % completed.length];
      final due = dayKey(now.add(Duration(days: i % 3 == 0 ? 0 : (i % 3 == 1 ? 1 + i % 9 : -(1 + i % 6)))));
      final status = i % 3 == 2 ? (i % 2 == 0 ? FollowUpStatus.done : FollowUpStatus.pending) : (i % 5 == 0 ? FollowUpStatus.booked : FollowUpStatus.pending);
      _followUps['f_$i'] = FollowUp(
        id: 'f_$i',
        ownerUid: _patients[t.token.patientId]!.ownerUid ?? '',
        patientId: t.token.patientId,
        clinicId: t.token.clinicId,
        doctorId: t.token.doctorId,
        dueDate: due,
        status: status,
        note: notes[i % notes.length],
      );
    }

    // ---- Logins (§5, D-18): Super Admin + one clinic login per clinic ----
    UserAccount login(String uid, String name, String email, UserRole role, String? clinicId, {LoginStatus status = LoginStatus.active, int ageDays = 90}) =>
        UserAccount(
          uid: uid,
          name: name,
          email: email,
          role: role,
          clinicId: clinicId,
          status: status,
          createdAt: now.subtract(Duration(days: ageDays)),
          invitedAt: now.subtract(Duration(days: ageDays)),
          lastLoginAt: status == LoginStatus.active ? now.subtract(Duration(hours: 1 + ageDays % 30)) : null,
        );
    for (final s in [
      login('u_admin', 'Sarbuland', 'admin@asani.app', UserRole.superAdmin, null, ageDays: 200),
      login('u_c_alshifa', 'Dr. Tariq Mehmood', 'clinic@alshifa.pk', UserRole.clinic, 'c_alshifa', ageDays: 150),
      login('u_c_citycare', 'Nasir Ali', 'clinic@citycare.pk', UserRole.clinic, 'c_citycare', ageDays: 18),
      login('u_c_modeltown', 'Dr. Usman Tariq', 'clinic@modeltownmedical.pk', UserRole.clinic, 'c_modeltown', ageDays: 100),
      login('u_c_dha', 'Mrs. Rubina Shah', 'clinic@dhafamily.pk', UserRole.clinic, 'c_dha', ageDays: 95),
      login('u_c_rehman', 'Dr. Abdul Rehman', 'clinic@rehmanclinic.pk', UserRole.clinic, 'c_rehman', ageDays: 110),
      login('u_c_clifton', 'Zara Hussain', 'clinic@cliftoncare.pk', UserRole.clinic, 'c_clifton', status: LoginStatus.invited, ageDays: 5),
    ]) {
      _staff[s.uid] = s;
    }

    // ---- Invoices (A-05, A-06) ----
    String month(int back) {
      final m = DateTime(now.year, now.month - back, 1);
      return '${m.year}-${m.month.toString().padLeft(2, '0')}';
    }

    DateTime due(int back) => DateTime(now.year, now.month - back, 1 + _settings.dueDays);
    void inv(String clinicId, int back, InvoiceStatus status, {DateTime? dueDate, PaymentMethod method = PaymentMethod.jazzCash}) {
      final c = _clinics[clinicId]!;
      final d = dueDate ?? due(back);
      _invoices['inv_${clinicId}_${month(back)}'] = Invoice(
        id: 'inv_${clinicId}_${month(back)}',
        clinicId: clinicId,
        month: month(back),
        amount: c.monthlyFee,
        dueDate: d,
        status: status,
        payment: status == InvoiceStatus.paid
            ? Payment(amount: c.monthlyFee, method: method, reference: 'TX${100000 + _rnd.nextInt(899999)}', date: d.subtract(const Duration(days: 2)), recordedBy: 'Sarbuland')
            : null,
      );
    }

    for (var b = 3; b >= 0; b--) {
      inv('c_alshifa', b, InvoiceStatus.paid, method: b.isEven ? PaymentMethod.bank : PaymentMethod.jazzCash);
      inv('c_dha', b, b == 0 ? InvoiceStatus.unpaid : InvoiceStatus.paid, dueDate: b == 0 ? now.add(const Duration(days: 3)) : null, method: PaymentMethod.easypaisa);
    }
    for (var b = 2; b >= 1; b--) {
      inv('c_modeltown', b, InvoiceStatus.paid);
    }
    inv('c_modeltown', 0, InvoiceStatus.overdue, dueDate: now.subtract(const Duration(days: 9)));
    inv('c_rehman', 2, InvoiceStatus.paid);
    inv('c_rehman', 1, InvoiceStatus.overdue, dueDate: now.subtract(const Duration(days: 22)));
    inv('c_rehman', 0, InvoiceStatus.overdue, dueDate: now.subtract(const Duration(days: 4)));
    _clinics['c_modeltown'] = _clinics['c_modeltown']!.copyWith(paidUntil: DateTime(now.year, now.month, 1));
    _clinics['c_rehman'] = _clinics['c_rehman']!.copyWith(paidUntil: DateTime(now.year, now.month - 1, 1));

    // ---- Activity (A-07) ----
    void act(String? clinicId, String name, UserRole role, String action, String target, Duration ago) =>
        _activity.add(ActivityLog(id: _id('log'), clinicId: clinicId, actorName: name, actorRole: role, action: action, target: target, at: now.subtract(ago)));
    act('c_alshifa', 'Al-Shifa Clinic', UserRole.clinic, 'changed doctor timings', 'Dr. Sana Riaz', const Duration(days: 2));
    act('c_alshifa', 'Al-Shifa Clinic', UserRole.clinic, 'added leave', 'Dr. Kamran Ahmed · ${Fmt0.day(leaveDay)}', const Duration(hours: 2));
    act('c_clifton', 'Sarbuland', UserRole.superAdmin, 'created clinic', 'Clifton Care Clinic', const Duration(days: 5));
    act('c_clifton', 'Sarbuland', UserRole.superAdmin, 'invited clinic login', 'clinic@cliftoncare.pk', const Duration(days: 5));
    act('c_rehman', 'System', UserRole.superAdmin, 'suspended clinic', 'Rehman Clinic · unpaid 15+ days', const Duration(days: 7));
    act('c_modeltown', 'System', UserRole.superAdmin, 'moved to grace', 'Model Town Medical · invoice overdue', const Duration(days: 9));
    act('c_dha', 'DHA Family Clinic', UserRole.clinic, 'changed doctor timings', 'Dr. Hina Shah', const Duration(days: 3, hours: 4));
    act('c_alshifa', 'Sarbuland', UserRole.superAdmin, 'recorded payment', '${month(0)} · Rs 3000 · Bank', const Duration(days: 6));
    act('c_citycare', 'City Care Clinic', UserRole.clinic, 'added doctor', 'Dr. Farah Naz · Dermatologist', const Duration(days: 2, hours: 3));
    act('c_dha', 'DHA Family Clinic', UserRole.clinic, 'added doctor', 'Dr. Nida Farooq · Dermatologist', const Duration(hours: 5));
    _addedAt['d_farah'] = now.subtract(const Duration(days: 2, hours: 3));
    _addedAt['d_nida'] = now.subtract(const Duration(hours: 5));
    act('c_dha', 'DHA Family Clinic', UserRole.clinic, 'exported visits', 'Last 30 days', const Duration(days: 1, hours: 2));
    _activity.sort((a, b) => b.at.compareTo(a.at));

    // ---- Super Admin notifications (D-93) ----
    void note(NotificationKind k, String clinicId, String body, Duration ago, {bool read = false, bool done = false}) =>
        _addNotification(k, clinicId, body, at: now.subtract(ago), read: read, resolved: done ? now.subtract(ago) : null);
    note(NotificationKind.pinReset, 'c_dha', 'asked to reset the manager PIN. Phone the manager first.', const Duration(minutes: 20));
    note(NotificationKind.paymentOverdue, 'c_modeltown', 'payment is 9 days overdue.', const Duration(hours: 1));
    note(NotificationKind.paymentOverdue, 'c_rehman', 'payment is 4 days overdue.', const Duration(hours: 1, minutes: 5));
    note(NotificationKind.pilotEnding, 'c_clifton', 'pilot ends in 3 days.', const Duration(hours: 2));
    note(NotificationKind.pinReset, 'c_citycare', 'asked to reset the manager PIN. Phone the manager first.', const Duration(hours: 5), read: true, done: true);
    note(NotificationKind.paymentOverdue, 'c_modeltown', 'payment is 8 days overdue.', const Duration(days: 1, hours: 1), read: true);
    note(NotificationKind.clinicStatus, 'c_rehman', 'was suspended. Invoice is unpaid.', const Duration(days: 7), read: true);
  }
}

class _UndoNext {
  _UndoNext(this.at, this.day, this.before);
  final DateTime at;
  final QueueDay day;
  final List<QueueToken> before;
}

/// Tiny date labels used in log lines (kept here so the data layer does not
/// depend on UI formatting).
abstract final class Fmt0 {
  static const _m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String day(String key) {
    final d = parseDayKey(key);
    return '${d.day} ${_m[d.month - 1]}';
  }

  static String date(DateTime d) => '${d.day} ${_m[d.month - 1]} ${d.year}';
}

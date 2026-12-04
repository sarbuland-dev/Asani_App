import 'dart:typed_data';

import 'package:asani_core/asani_core.dart';

/// Repository contracts. Screens and providers depend only on these, so the
/// demo backend can be swapped for Firebase without touching the UI
/// (ARCHITECTURE.md §4: UI → provider → repository → backend).

/// [offline]: a signed-in person opened the app and the account could not be
/// read for lack of internet; the saved tokens are shown (D-74).
enum AuthStatus { signedOut, codeSent, needsProfile, signedIn, offline }

class AuthState {
  const AuthState(this.status, {this.user, this.pendingEmail, this.offlineUid});
  final AuthStatus status;
  final AppUser? user;

  /// The email a login code was sent to (S-03).
  final String? pendingEmail;

  /// Whose saved tokens to show while [AuthStatus.offline].
  final String? offlineUid;
}

/// Patient login (D-52): "Continue with email" + a 6-digit email code, then profile setup with a
/// required, unverified phone. Every method throws [AppException] with one of these codes:
/// `invalid-email`, `invalid-code`, `code-expired`, `too-many-requests`, `phone-taken`,
/// `invalid-phone`, `network` (plus `unknown`).
abstract interface class AuthRepository {
  Stream<AuthState> watchAuth();
  AuthState get current;

  /// Sends a 6-digit code to [email] (the app accepts it for 1 minute). Also used to resend.
  Future<void> sendEmailOtp(String email);

  /// Signs in with the code; the router then shows profile setup or Home.
  Future<void> verifyEmailOtp(String email, String code);

  /// First login: creates the account and the "Self" profile. [phone] is any accepted
  /// Pakistani mobile format; it is saved as +923XXXXXXXXX and not verified.
  Future<void> createProfile({required String name, required int age, required Gender gender, required String phone});

  /// Account → Phone: one phone = one app account (`phone-taken`).
  Future<void> updatePhone(String phone);
  Future<void> updateName(String name);
  Future<void> setCity(String city);
  /// Account-wide queue alerts on/off (D-18), synced to every phone.
  Future<void> setQueueAlerts(bool enabled);
  void cancelLogin();

  /// "Try again" on the offline screen. Returns after one attempt.
  Future<void> retryAccount();
  Future<void> signOut();
  Future<void> deleteAccount();
}

abstract interface class ClinicRepository {
  /// Cities that have at least one visible clinic, A-Z.
  Stream<List<String>> watchCities();
  Stream<List<Clinic>> watchClinics(String city);
  Stream<Clinic?> watchClinic(String clinicId);
  Stream<List<Doctor>> watchDoctors(String clinicId);
  Stream<Doctor?> watchDoctor(String doctorId);
  Stream<List<Clinic>> watchRecentClinics();
  Stream<Map<String, List<Doctor>>> watchDoctorsByClinic();
}

abstract interface class QueueRepository {
  /// doctors/{doctorId}/days/{date}
  Stream<QueueDay> watchDay(String doctorId, String date);
}

class QueueAlert {
  const QueueAlert({required this.tokenId, required this.step, required this.title, required this.body});
  final String tokenId;
  final QueueStep step;
  final String title;
  final String body;
}

/// In-app notifications list (PRD D-45): every push we sent, last 30 days.
abstract interface class NotificationRepository {
  /// Newest first, last 30 days.
  Stream<List<AppNotification>> watchNotifications();

  /// When the list was last opened; newer ones are unread.
  Stream<DateTime?> watchSeenAt();

  /// Opening the list marks everything read.
  Future<void> markAllSeen();
}

abstract interface class TokenRepository {
  Stream<List<Token>> watchMyTokens();

  /// My tokens created before [before], newest first: My Tokens → Past "Load older"
  /// (the live list holds the latest 100 only). Empty when there are no more.
  Future<List<Token>> loadOlderTokens(DateTime before, {int limit = 50});
  Stream<Token?> watchToken(String tokenId);
  Future<Token> bookToken({required String clinicId, required String doctorId, required String patientId, required String date});
  Future<void> cancelToken(String tokenId);

  /// Queue notifications (PRD F-06). Real push (FCM) replaces this later.
  Stream<QueueAlert> get alerts;
}

abstract interface class PatientRepository {
  Stream<List<Patient>> watchMyPatients();
  Future<Patient> addPatient({required String name, int? age, required Gender gender, required Relation relation, String? patientPhone});
  Future<void> updatePatient(Patient patient, {int? age});
  Future<void> removePatient(String patientId);
}

/// Profile photos (D-87, board P17): one small JPEG per person, private to the family.
abstract interface class PhotoRepository {
  /// Who has a photo (profile id → when it last changed).
  Stream<Map<String, DateTime>> watchStamps();

  /// The photo's bytes, or null when it cannot be read now.
  Future<Uint8List?> load(String patientId, DateTime stamp);

  /// Stores [jpeg] as the person's photo, replacing the old one.
  Future<void> save(String patientId, Uint8List jpeg);

  Future<void> remove(String patientId);

  /// Every photo of this account (account deletion).
  Future<void> removeAll();
}

abstract interface class FollowUpRepository {
  Stream<List<FollowUp>> watchMyFollowUps();
}

abstract interface class SettingsRepository {
  Stream<AppSettings> watchSettings();
  AppSettings get settings;
  Future<void> update(AppSettings settings);
}

class AppSettings {
  const AppSettings({this.introSeen = false, this.primerShown = false, this.notificationsAllowed = false, this.autoAdvanceQueue = true});
  /// Intro pages (S-00) were shown once (D-16). Unused since the intro was removed (D-28).
  final bool introSeen;
  final bool primerShown;
  final bool notificationsAllowed;

  /// Demo only: the simulated receptionist moves queues forward on a timer.
  final bool autoAdvanceQueue;

  AppSettings copyWith({bool? introSeen, bool? primerShown, bool? notificationsAllowed, bool? autoAdvanceQueue}) => AppSettings(
        introSeen: introSeen ?? this.introSeen,
        primerShown: primerShown ?? this.primerShown,
        notificationsAllowed: notificationsAllowed ?? this.notificationsAllowed,
        autoAdvanceQueue: autoAdvanceQueue ?? this.autoAdvanceQueue,
      );

  Map<String, Object?> toMap() =>
      {'introSeen': introSeen, 'primerShown': primerShown, 'notificationsAllowed': notificationsAllowed, 'autoAdvanceQueue': autoAdvanceQueue};

  factory AppSettings.fromMap(Map m) => AppSettings(
        introSeen: (m['introSeen'] as bool?) ?? false,
        primerShown: (m['primerShown'] as bool?) ?? false,
        notificationsAllowed: (m['notificationsAllowed'] as bool?) ?? false,
        autoAdvanceQueue: (m['autoAdvanceQueue'] as bool?) ?? true,
      );
}

/// Developer controls that stand in for the clinic desktop app (queue-sim).
abstract interface class QueueSimulator {
  Future<void> advanceQueue(String doctorId);
  List<Doctor> doctorsWithMyActiveTokens();
}

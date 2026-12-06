import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/env.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../features/admin/activity_screen.dart';
import '../../features/admin/admin_settings_screen.dart';
import '../../features/admin/clinic_detail_screen.dart';
import '../../features/admin/clinics_screen.dart';
import '../../features/admin/dashboard_screen.dart';
import '../../features/admin/defaulters_screen.dart';
import '../../features/admin/notifications_screen.dart';
import '../../features/admin/new_clinic_screen.dart';
import '../../features/admin/payments_screen.dart';
import '../../features/admin/same_doctor_screen.dart';
import '../../features/auth/clinic_waiting_screen.dart';
import '../../features/auth/confirm_link_screen.dart';
import '../../features/auth/password_done_screen.dart';
import '../../features/auth/link_problem_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/set_password_screen.dart';
import '../../features/billing/billing_screen.dart';
import '../../features/doctors/clinic_doctors_screen.dart';
import '../../features/followups/follow_ups_screen.dart';
import '../../features/help/help_screen.dart';
import '../../features/patients/patients_screen.dart';
import '../../features/queue/queue_board_screen.dart';
import '../../features/settings/clinic_settings_screen.dart';
import '../../features/shell/app_shell.dart';
import '../../features/summary/summary_screen.dart';
import '../../features/upcoming/upcoming_screen.dart';
import '../widgets/pin_gate.dart';

/// Where each role lands after login (§5.3).
String homeFor(UserAccount? u) => switch (u?.role) {
      null => '/login',
      UserRole.superAdmin => '/admin',
      _ => '/queue',
    };

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(currentUserProvider, (prev, next) {
    if (prev?.uid != next?.uid || prev?.role != next?.role) refresh.value++;
  });
  ref.listen(needsNewPasswordProvider, (prev, next) => refresh.value++);
  ref.listen(emailLinkProblemProvider, (prev, next) => refresh.value++);
  ref.listen(pendingEmailLinkProvider, (prev, next) => refresh.value++);
  ref.listen(passwordDoneProvider, (prev, next) => refresh.value++);
  // D-76: leave (or enter) the waiting screen when the clinic's status changes.
  ref.listen(ownClinicPendingProvider, (prev, next) => refresh.value++);
  ref.onDispose(refresh.dispose);

  NoTransitionPage<void> page(Widget child) => NoTransitionPage(child: child);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refresh,
    redirect: (context, state) {
      final user = ref.read(currentUserProvider);
      final path = state.uri.path;
      // Each site serves one side only: the clinic site never opens /admin, and the Super Admin site never
      // opens the clinic pages. A login of the wrong side is signed out.
      final site = Env.site;
      if (site == SiteKind.clinic && (path == '/admin' || path.startsWith('/admin/'))) return '/login';
      if (site == SiteKind.admin && path == '/login') return '/admin/login';
      if (user != null && site != SiteKind.any && (user.role == UserRole.superAdmin) != (site == SiteKind.admin)) {
        Future.microtask(() => ref.read(repositoryProvider).signOut());
        return site == SiteKind.admin ? '/admin/login' : '/login';
      }
      // D-81: an email link waits for "Continue", whoever is signed in here.
      if (ref.read(pendingEmailLinkProvider) != null) return path == '/confirm' ? null : '/confirm';
      // D-89: a new password was just set from a reset email: say so, then log in again.
      final done = ref.read(passwordDoneProvider);
      if (done != null) {
        final target = done.saved ? '/password-set' : '/set-password';
        return path == target ? null : target;
      }
      if (path == '/password-set') return user == null ? '/login' : homeFor(user);
      if (user == null) {
        // D-77: no button leads here; the Super Admin opens /admin (and returns to it after logging out).
        if (path == '/admin' || path.startsWith('/admin/')) return path == '/admin/login' ? null : '/admin/login';
        return path == '/login' ? null : '/login';
      }
      if (path == '/admin/login') return homeFor(user);
      // D-79: a link that failed says so, instead of only showing whoever is signed in here.
      if (ref.read(emailLinkProblemProvider)) return path == '/link-problem' ? null : '/link-problem';
      if (path == '/link-problem') return homeFor(user);
      // D-52: an invite / reset link signed this browser in; the password comes first.
      if (ref.read(needsNewPasswordProvider)) return path == '/set-password' ? null : '/set-password';
      if (path == '/set-password' || path == '/confirm') return homeFor(user);
      if (ref.read(ownClinicPendingProvider)) return path == '/waiting' ? null : '/waiting';
      if (path == '/waiting') return homeFor(user);
      if (path == '/login' || path == '/') return homeFor(user);
      final isAdminArea = path.startsWith('/admin');
      if (user.role == UserRole.superAdmin) return isAdminArea ? null : '/admin';
      if (isAdminArea) return '/queue';
      if (user.clinicId == null) return '/login';
      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (c, s) => '/login'),
      GoRoute(path: '/login', pageBuilder: (c, s) => page(const LoginScreen())),
      GoRoute(path: '/admin/login', pageBuilder: (c, s) => page(const LoginScreen(admin: true))),
      GoRoute(path: '/set-password', pageBuilder: (c, s) => page(const SetPasswordScreen())),
      GoRoute(path: '/password-set', pageBuilder: (c, s) => page(const PasswordDoneScreen())),
      GoRoute(path: '/waiting', pageBuilder: (c, s) => page(const ClinicWaitingScreen())),
      GoRoute(path: '/link-problem', pageBuilder: (c, s) => page(const LinkProblemScreen())),
      GoRoute(path: '/confirm', pageBuilder: (c, s) => page(const ConfirmLinkScreen())),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/queue', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => QueueBoardScreen(id)))),
          GoRoute(path: '/patients', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => PatientsScreen(id)))),
          GoRoute(
            path: '/patients/:id',
            pageBuilder: (c, s) => page(ClinicScope(builder: (id) => PatientsScreen(id, initialPatientId: s.pathParameters['id']!))),
          ),
          GoRoute(path: '/follow-ups', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => FollowUpsScreen(id)))),
          GoRoute(path: '/summary', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => SummaryScreen(id)))),
          GoRoute(path: '/upcoming', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => UpcomingScreen(id)))), // D-42
          GoRoute(path: '/doctors', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => ClinicDoctorsScreen(id)))),
          GoRoute(path: '/password', redirect: (c, s) => '/settings'),
          GoRoute(path: '/settings', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => ClinicSettingsScreen(id)))),
          GoRoute(path: '/billing', pageBuilder: (c, s) => page(ClinicScope(builder: (id) => PinGuard(clinicId: id, child: BillingScreen(id)))) /* D-41 */),
          GoRoute(path: '/help', pageBuilder: (c, s) => page(const HelpScreen())),
          // Super admin (§7)
          GoRoute(path: '/admin', pageBuilder: (c, s) => page(const AdminDashboardScreen())),
          GoRoute(path: '/admin/clinics', pageBuilder: (c, s) => page(ClinicsScreen(initialStatus: s.uri.queryParameters['status'], initialQuery: s.uri.queryParameters['q']))),
          GoRoute(path: '/admin/clinics/new', pageBuilder: (c, s) => page(const NewClinicScreen())),
          GoRoute(path: '/admin/notifications', pageBuilder: (c, s) => page(const NotificationsScreen())), // D-93
          GoRoute(
            path: '/admin/clinics/:id',
            pageBuilder: (c, s) => page(ClinicDetailScreen(clinicId: s.pathParameters['id']!, focus: s.uri.queryParameters['focus'])),
          ),
          GoRoute(
            path: '/admin/clinics/:id/queue',
            pageBuilder: (c, s) => page(QueueBoardScreen(s.pathParameters['id']!, readOnly: true)),
          ),
          GoRoute(path: '/admin/payments', pageBuilder: (c, s) => page(const PaymentsScreen())),
          GoRoute(path: '/admin/defaulters', pageBuilder: (c, s) => page(const DefaultersScreen())),
          GoRoute(path: '/admin/activity', pageBuilder: (c, s) => page(const ActivityScreen())),
          GoRoute(path: '/admin/doctors', pageBuilder: (c, s) => page(const SameDoctorScreen())), // A-09, D-32
          GoRoute(path: '/admin/settings', pageBuilder: (c, s) => page(const AdminSettingsScreen())),
        ],
      ),
    ],
    // An email link's "#access_token=…" or "#error=…" is not a page: signed-out people get the login.
    errorPageBuilder: (c, s) => page(ref.read(currentUserProvider) == null
        ? const LoginScreen()
        : const Scaffold(body: Center(child: Text('Page not found')))),
  );
});

/// Gives a clinic page the logged-in clinic's id.
class ClinicScope extends ConsumerWidget {
  const ClinicScope({super.key, required this.builder});
  final Widget Function(String clinicId) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(currentUserProvider)?.clinicId;
    if (id == null) return const SizedBox.shrink();
    return builder(id);
  }
}

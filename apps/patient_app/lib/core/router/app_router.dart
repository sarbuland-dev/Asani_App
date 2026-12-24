import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../../features/account/account_screen.dart';
import '../../features/auth/intro_screen.dart';
import '../../features/auth/login_stage.dart';
import '../../features/auth/otp_screen.dart';
import '../../features/auth/email_screen.dart';
import '../../features/auth/profile_setup_screen.dart';
import '../../features/auth/splash_screen.dart';
import '../../features/booking/booking_screen.dart';
import '../../features/clinic/clinic_screen.dart';
import '../../features/clinic/doctor_profile_screen.dart';
import '../../features/family/family_screen.dart';
import '../../features/family/profile_detail_screen.dart';
import '../../features/family/person_setup.dart';
import '../../features/photos/change_photo_screen.dart';
import '../widgets/ring_flight.dart';
import 'line_page.dart';
import 'reveal.dart';
import '../../features/home/home_screen.dart';
import '../../features/notifications/notifications_list_screen.dart';
import '../../features/notifications/primer_screen.dart';
import '../../features/offline/saved_slip_screen.dart';
import '../../features/offline/offline_parts.dart';
import '../../features/offline/saved_tokens_screen.dart';
import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';

import '../../features/search/search_tabs_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/token/token_screen.dart';
import '../../features/token/token_slip_screen.dart';
import '../../features/tokens/tokens_screen.dart';
import '../widgets/dead_end.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// S-01 stays on screen at least this long on every launch (PRD D-25).
const splashMinDuration = Duration(milliseconds: 1500);

/// Turns true once the splash has been ON SCREEN for [splashMinDuration].
/// The count starts when the splash draws its first frame ([start]), not when
/// the app starts loading: on a slow phone the old timer ran out before the
/// splash was visible, so it was skipped.
class SplashTimer extends Notifier<bool> {
  Timer? _timer;

  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return false;
  }

  void start() {
    if (state || _timer != null) return;
    _timer = Timer(splashMinDuration, () => state = true);
  }
}

final splashDoneProvider = NotifierProvider<SplashTimer, bool>(SplashTimer.new);

/// Re-runs the router redirect whenever the auth state or the splash timer changes.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(Ref ref) {
    ref.listen(authStateProvider, (_, _) => notifyListeners());
    ref.listen(splashDoneProvider, (_, _) => notifyListeners());
    ref.listen(offlineEndingProvider, (_, _) => notifyListeners());
    ref.listen(loginEndingProvider, (_, _) => notifyListeners());
  }
}

/// Every route builds Flutter's own MaterialPage. go_router looks for a
/// different package's MaterialApp, finds none and would otherwise show each
/// page with no transition at all (B12; the movement is DESIGN.md §9, D-63).
Page<void> _page(GoRouterState s, Widget child) => MaterialPage<void>(key: s.pageKey, name: s.name ?? s.path, child: child);

/// A page the line runs to: the pressed button becomes the line, the line becomes the page's main shape (board P11).
Page<void> _line(GoRouterState s, Widget child, {Widget? Function(Animation<double>, Widget)? ending}) =>
    LinePage<void>(key: s.pageKey, name: s.name ?? s.path, ending: ending, child: child);

/// A page that does not slide in from the right (D-105): the booked token rises, Home and the login settle into place.
Page<void> _special(GoRouterState s, PageEnter enter, Widget child) => CustomTransitionPage<void>(
      key: s.pageKey,
      name: s.name ?? s.path,
      transitionDuration: PageReveal.center == null ? AsaniPageTransitionsBuilder.duration : PageReveal.duration,
      reverseTransitionDuration: const Duration(milliseconds: 320),
      transitionsBuilder: (context, a, b, child) {
        if (PageReveal.center != null && !PageReveal.leaving) {
          if (!a.isCompleted) return PageReveal.open(a, child);
          PageReveal.center = null;
        }
        return AsaniPageTransitionsBuilder.build(enter, context, a, b, child);
      },
      child: child,
    );

/// A page that opens out of a person's ring; the page draws that itself (RingFlight).
Page<void> _ring(GoRouterState s, Widget child) => CustomTransitionPage<void>(
      key: s.pageKey,
      name: s.name ?? s.path,
      transitionDuration: RingFlight.enter,
      reverseTransitionDuration: RingFlight.leave,
      transitionsBuilder: (_, _, _, child) => child,
      child: child,
    );

/// The code page takes the place of the email page without moving: both have the same green top.
Page<void> _still(GoRouterState s, Widget child) => CustomTransitionPage<void>(
      key: s.pageKey,
      name: s.name ?? s.path,
      transitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, a, b, child) => FadeTransition(opacity: a, child: PageBackdrop(child: child)),
      child: child,
    );

final routerProvider = Provider<GoRouter>((ref) {
  LineKit.whenOpen = LineRoute.whenOpen;
  final refresh = _AuthListenable(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final loc = state.matchedLocation;
      final onLogin = loc.startsWith('/login');
      if (auth.isLoading && !auth.hasValue) return loc == '/splash' ? null : '/splash';
      // Keep the splash for its minimum time. Only holds while we ARE on the
      // splash, so a notification tap that opens a token is never sent back.
      if (loc == '/splash' && !ref.read(splashDoneProvider)) return null;
      final status = auth.value?.status ?? AuthStatus.signedOut;
      // The code page draws its tick first, and Your profile goes on to the photo step; then the next page opens (D-109).
      if ((loc == '/login/otp' || (loc == '/login/profile' && status == AuthStatus.signedIn)) && ref.read(loginEndingProvider) && (status == AuthStatus.signedIn || status == AuthStatus.needsProfile)) {
        return null;
      }
      switch (status) {
        case AuthStatus.signedOut:
          // First launch: intro pages once, then phone login (D-29).
          if (!ref.read(settingsRepositoryProvider).settings.introSeen) return loc == '/intro' ? null : '/intro';
          return loc == '/login/email' ? null : '/login/email';
        case AuthStatus.codeSent:
          return (loc == '/login/otp' || loc == '/login/email') ? null : '/login/otp';
        case AuthStatus.needsProfile:
          return loc == '/login/profile' ? null : '/login/profile';
        case AuthStatus.offline:
          return loc.startsWith('/offline') ? null : '/offline';
        case AuthStatus.signedIn:
          // The offline page says "You're back online" first, then Home opens (D-109).
          if (loc == '/offline' && !ref.read(offlineEndingProvider)) return null;
          if (onLogin || loc == '/splash' || loc == '/intro' || loc.startsWith('/offline')) return '/home';
          return null;
      }
    },
    // An unknown link shows an Asani page, not the router's own error text (B9).
    errorPageBuilder: (_, s) => _page(
        s, const NotFoundScreen(icon: Icons.link_off_rounded, title: 'Page not found', message: 'This link does not open anything.')),
    routes: [
      GoRoute(path: '/splash', pageBuilder: (_, s) => _page(s, const SplashScreen())),
      GoRoute(path: '/intro', pageBuilder: (_, s) => _special(s, PageEnter.settle, const IntroScreen())),
      GoRoute(path: '/offline', pageBuilder: (_, s) => _page(s, const SavedTokensScreen())),
      GoRoute(path: '/offline/slip/:tokenId', pageBuilder: (_, s) => _line(s, SavedSlipScreen(tokenId: s.pathParameters['tokenId']!))),
      GoRoute(path: '/login/email', pageBuilder: (_, s) => _special(s, PageEnter.settle, const EmailScreen())),
      GoRoute(path: '/login/otp', pageBuilder: (_, s) => _still(s, const OtpScreen())),
      GoRoute(path: '/login/profile', pageBuilder: (_, s) => _special(s, PageEnter.settle, const ProfileSetupScreen())),
      StatefulShellRoute(
        pageBuilder: (_, s, shell) => _special(s, PageEnter.settle, MainShell(shell: shell)),
        navigatorContainerBuilder: (_, shell, children) => TabStage(index: shell.currentIndex, children: children),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', pageBuilder: (_, s) => _page(s, const HomeScreen()))]),
          StatefulShellBranch(routes: [GoRoute(path: '/tokens', pageBuilder: (_, s) => _page(s, const TokensScreen()))]),
          StatefulShellBranch(routes: [GoRoute(path: '/family', pageBuilder: (_, s) => _page(s, const FamilyScreen()))]),
          StatefulShellBranch(routes: [GoRoute(path: '/account', pageBuilder: (_, s) => _page(s, const AccountScreen()))]),
        ],
      ),
      // Clinics | Doctors tabs (D-31): /search?q=… or /search?tab=doctors&speciality=heart
      GoRoute(
        path: '/search',
        pageBuilder: (_, s) => _line(s, SearchTabsScreen(
          initialQuery: s.uri.queryParameters['q'] ?? '',
          doctors: s.uri.queryParameters['tab'] == 'doctors',
          speciality: Speciality.fromKey(s.uri.queryParameters['speciality']),
        )),
      ),
      GoRoute(path: '/clinic/:clinicId', pageBuilder: (_, s) => _line(s, ClinicScreen(clinicId: s.pathParameters['clinicId']!))),
      // S-07b doctor profile (board P3b): from Search by doctor → Book token.
      GoRoute(
        path: '/doctor/:clinicId/:doctorId',
        pageBuilder: (_, s) => _line(s, DoctorProfileScreen(clinicId: s.pathParameters['clinicId']!, doctorId: s.pathParameters['doctorId']!)),
      ),
      // Clinic QR deep link (PRD F-11).
      GoRoute(path: '/c/:clinicId', redirect: (_, s) => '/clinic/${s.pathParameters['clinicId']}'),
      GoRoute(
        path: '/book/:clinicId/:doctorId',
        pageBuilder: (_, s) => _line(s, BookingScreen(
          clinicId: s.pathParameters['clinicId']!,
          doctorId: s.pathParameters['doctorId']!,
          initialPatientId: s.uri.queryParameters['patient'],
          initialDate: s.uri.queryParameters['date'],
        )),
      ),
      // The booked token shows on the booking page itself (D-109); an old link opens the token.
      GoRoute(path: '/booked/:tokenId', redirect: (_, s) => '/token/${s.pathParameters['tokenId']}'),
      GoRoute(path: '/token/:tokenId', pageBuilder: (_, s) => _line(s, TokenScreen(tokenId: s.pathParameters['tokenId']!))),
      GoRoute(path: '/token/:tokenId/slip', pageBuilder: (_, s) => _line(s, TokenSlipScreen(tokenId: s.pathParameters['tokenId']!))),
      // The ring round the new person opens as the page under it.
      GoRoute(
        path: '/family/new',
        pageBuilder: (_, s) => _line(
          s,
          PersonSetup(
            relation: Relation.values.where((r) => r.name == s.uri.queryParameters['relation']).firstOrNull,
            toBooking: s.uri.queryParameters['from'] == 'booking',
          ),
          ending: (a, child) => PageReveal.center != null && PageReveal.leaving && a.status == AnimationStatus.reverse
              ? PageReveal.leave(a, PageBackdrop(child: child))
              : null,
        ),
      ),
      GoRoute(
        path: '/family/:patientId',
        pageBuilder: (_, s) => _ring(s, ProfileDetailScreen(patientId: s.pathParameters['patientId']!, from: s.extra is RingSpot ? s.extra! as RingSpot : null)),
      ),
      GoRoute(
        path: '/family/:patientId/photo',
        pageBuilder: (_, s) => _ring(s, ChangePhotoScreen(patientId: s.pathParameters['patientId']!, from: s.extra is RingSpot ? s.extra! as RingSpot : null)),
      ),
      GoRoute(path: '/family/:patientId/edit', pageBuilder: (_, s) => _line(s, EditPersonScreen(patientId: s.pathParameters['patientId']!))),
      // S-17 primer as a bottom sheet (board P4, D-50).
      GoRoute(path: '/notifications', pageBuilder: (_, s) => BottomSheetPage(key: s.pageKey, child: PrimerScreen(next: s.uri.queryParameters['next']))),
      GoRoute(path: '/inbox', pageBuilder: (_, s) => _line(s, const NotificationsListScreen())), // S-19, D-45
    ],
  );
});

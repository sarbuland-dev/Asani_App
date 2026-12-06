import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/utils/email_link.dart';
import 'data/clinic_repository.dart';
import 'data/demo_clinic_repository.dart';
import 'data/providers.dart';
import 'data/supabase_clinic_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, FlutterAuthClientOptions, AuthFlowType, SharedPreferencesLocalStorage;

/// Asani Clinic Web (PRD-CLINIC-WEB): clinic dashboard + super admin.
///
/// `--dart-define=BACKEND=supabase`: Supabase (D-52, the same project as the
/// patient app). Without it: the in-memory demo backend.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // D-77: plain addresses, so the Super Admin opens /admin. A hosted copy must serve index.html for every path.
  usePathUrlStrategy();
  ClinicRepository repo;
  var linkProblem = false;
  EmailLink? waitingLink;
  if (Env.useSupabase) {
    // An invite / reset email link lands here with "#access_token=…&type=invite|recovery", or "#error=…" when it
    // no longer works. Read it before Supabase consumes the link (D-52, D-79).
    final link = EmailLink.parse(Uri.base.fragment);
    if (link.tokenHash != null) waitingLink = link; // D-81: used only when the person presses Continue
    try {
      await Supabase.initialize(
        url: Env.supabaseUrl,
        publishableKey: Env.supabaseKey,
        // Server-sent links (invites, resets) carry the session in the URL fragment.
        // A tab opened at /admin keeps its own saved session, so one browser can hold a clinic tab and a
        // Super Admin tab at the same time (they no longer log each other in or out).
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.implicit,
          localStorage: Uri.base.path.startsWith('/admin') ? SharedPreferencesLocalStorage(persistSessionKey: 'sb-admin-auth-token') : null,
        ),
      );
      repo = await SupabaseClinicRepository.create(link: link);
      linkProblem = link.problemFor(repo.currentUser?.uid);
    } catch (e) {
      runApp(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Supabase setup failed.\n\n$e', textAlign: TextAlign.center)))),
      ));
      return;
    }
  } else {
    repo = DemoClinicRepository();
  }
  runApp(ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo), initialLinkProblemProvider.overrideWithValue(linkProblem),
      initialEmailLinkProvider.overrideWithValue(waitingLink),
    ],
    child: const ClinicWebApp(),
  ));
}

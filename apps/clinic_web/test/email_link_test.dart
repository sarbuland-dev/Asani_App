// D-79: what an invite / reset link does, above all in a browser where someone
// else is already signed in.
import 'dart:convert';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/config/env.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/core/utils/email_link.dart';
import 'package:clinic_web/data/clinic_repository.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

String _token(String user) {
  String part(Map<String, Object> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': user})}.c2ln';
}

void main() {
  test('only the login in the link is asked for a password', () {
    final invite = EmailLink.parse('access_token=${_token('clinic-1')}&refresh_token=r&type=invite');
    expect(invite.asksPasswordOf('clinic-1'), isTrue);
    expect(invite.problemFor('clinic-1'), isFalse);
    // The link did not sign in: the Super Admin who was here must not get the password page.
    expect(invite.asksPasswordOf('super-admin'), isFalse);
    expect(invite.problemFor('super-admin'), isTrue);
    expect(invite.problemFor(null), isTrue);
  });

  test('a used or old link is a problem; a normal address is not', () {
    for (final used in ['error=access_denied&error_code=otp_expired&error_description=x', '/error=access_denied']) {
      expect(EmailLink.parse(used).problemFor('super-admin'), isTrue, reason: used);
    }
    for (final plain in ['', '/login', 'section=2']) {
      final link = EmailLink.parse(plain);
      expect(link.problemFor('super-admin'), isFalse, reason: plain);
      expect(link.asksPasswordOf('super-admin'), isFalse, reason: plain);
    }
    expect(EmailLink.parse('access_token=broken&type=recovery').problemFor('super-admin'), isTrue);
  });

  testWidgets('a failed link in a signed-in browser says so before showing the dashboard', (t) async {
    AppText.useGoogleFonts = false;
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await inter.load();
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = DemoClinicRepository(simulate: false);
    final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo), initialLinkProblemProvider.overrideWithValue(true)]);
    addTearDown(() {
      container.dispose();
      repo.dispose();
    });
    await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ClinicWebApp()));
    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // Signed out: the login page explains.
    await settle();
    expect(find.textContaining('That email link has expired'), findsOneWidget);

    final signIn = repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword);
    await settle();
    await signIn;
    expect(container.read(routerProvider).state.uri.path, '/link-problem');
    expect(find.text("This email link didn't work"), findsOneWidget);
    expect(find.textContaining(Env.adminEmail), findsOneWidget);

    await t.tap(find.text('Stay signed in'));
    await settle();
    expect(container.read(routerProvider).state.uri.path, '/admin');
  });

  test('a new link waits for Continue and is not a problem yet', () {
    final link = EmailLink.parse('token_hash=abc123&type=invite');
    expect(link.tokenHash, 'abc123');
    expect(link.problemFor(null), isFalse);
    expect(link.problemFor('super-admin'), isFalse);
    expect(link.asksPasswordOf('super-admin'), isFalse);
    expect(EmailLink.parse('token_hash=abc123&type=signup').tokenHash, isNull);
  });

  group('the Continue page', () {
    late DemoClinicRepository repo;
    late ProviderContainer container;

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    String path() => container.read(routerProvider).state.uri.path;

    /// The website as opened from an email: [hash] is chosen once the demo clinic exists.
    Future<String> open(WidgetTester t, {bool adminSignedIn = false, bool dead = false}) async {
      AppText.useGoogleFonts = false;
      final inter = FontLoader('Inter');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
        inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
      }
      await inter.load();
      t.view.physicalSize = const Size(1440, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      repo = DemoClinicRepository(simulate: false);
      final signIn = repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword);
      await settle(t);
      await signIn;
      final make = repo.createClinic(NewClinicDraft()
        ..name = 'Link Clinic'
        ..area = 'Gulberg'
        ..address = 'MM Alam Road'
        ..phone = '042-3500000'
        ..location = const GeoPoint(31.51, 74.35)
        ..ownerName = 'Dr. Owner'
        ..ownerPhone = '+923001234567'
        ..email = 'link@newclinic.pk');
      await settle(t);
      final clinic = await make;
      if (!adminSignedIn) {
        final out = repo.signOut();
        await settle(t);
        await out;
      }
      final hash = dead ? 'invite-nobody' : 'invite-${clinic.id}';
      container = ProviderContainer(overrides: [
        repositoryProvider.overrideWithValue(repo),
        initialEmailLinkProvider.overrideWithValue(EmailLink(type: 'invite', tokenHash: hash)),
      ]);
      addTearDown(() {
        container.dispose();
        repo.dispose();
      });
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ClinicWebApp()));
      await settle(t);
      return hash;
    }

    testWidgets('opening the page uses nothing; Continue opens Set password', (t) async {
      final hash = await open(t);
      expect(path(), '/confirm');
      expect(find.text('Welcome to Asani'), findsOneWidget);
      container.read(routerProvider).go('/login');
      await settle(t);
      expect(path(), '/confirm');
      expect(repo.usedEmailLinks, isEmpty, reason: 'only Continue may use the link');
      expect(repo.currentUser, isNull);

      await t.tap(find.text('Continue'));
      await settle(t);
      expect(repo.usedEmailLinks, {hash});
      expect(path(), '/set-password');
      expect(find.text('link@newclinic.pk'), findsOneWidget);
    });

    testWidgets('a dead link says so and signs nobody out; the admin is warned first', (t) async {
      await open(t, adminSignedIn: true, dead: true);
      expect(path(), '/confirm');
      expect(find.textContaining('This browser is signed in as ${Env.adminEmail}'), findsOneWidget);
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(find.textContaining('expired or was already used'), findsOneWidget);
      expect(repo.currentUser?.email, Env.adminEmail);
      await t.tap(find.text('Cancel'));
      await settle(t);
      expect(path(), '/admin');
    });
  });
}

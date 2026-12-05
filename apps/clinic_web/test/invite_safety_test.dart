// D-80, on demo data: the fixes for the 1 December Super Admin report (P2, P6, P7, P9).
import 'dart:io';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/config/env.dart';
import 'package:clinic_web/core/errors/app_exception.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/clinic_repository.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Offline extends DemoClinicRepository {
  _Offline() : super(simulate: false);
  @override
  Future<void> sendPasswordReset(String email) async => throw AppException.offline;
}

late DemoClinicRepository repo;
late ProviderContainer container;

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> start(WidgetTester t, [DemoClinicRepository? r]) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  repo = r ?? DemoClinicRepository(simulate: false);
  container = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
  addTearDown(() {
    container.dispose();
    repo.dispose();
  });
  await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ClinicWebApp()));
  await settle(t);
}

Future<T> real<T>(WidgetTester t, Future<T> Function() job) async {
  final future = job();
  await settle(t);
  return future;
}

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await settle(t);
  await t.tap(f);
  await settle(t);
}

String get location => container.read(routerProvider).state.uri.path;

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await inter.load();
  });

  testWidgets('P2 a new clinic stays on Set password until one is really saved', (t) async {
    await start(t);
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    final clinic = await real(
        t,
        () => repo.createClinic(NewClinicDraft()
          ..name = 'Reload Clinic'
          ..area = 'Gulberg'
          ..address = 'MM Alam Road'
          ..phone = '042-3500000'
          ..location = const GeoPoint(31.51, 74.35)
          ..ownerName = 'Dr. Owner'
          ..ownerPhone = '+923001234567'
          ..email = 'reload@newclinic.pk'));
    await real(t, () => repo.signOut());
    repo.clinicOpensInviteLink(clinic.id);
    await settle(t);
    expect(location, '/set-password');
    // Typing another address (as after a reload) cannot skip it.
    for (final path in ['/queue', '/waiting', '/login']) {
      container.read(routerProvider).go(path);
      await settle(t);
      expect(location, '/set-password', reason: path);
    }
    expect(find.text('Your password is set'), findsNothing);

    await t.enterText(find.byType(TextField).first, '        ');
    await t.enterText(find.byType(TextField).last, '        ');
    await press(t, find.text('Save password'));
    expect(location, '/set-password', reason: 'spaces are not a password');

    await t.enterText(find.byType(TextField).first, 'a-real-password');
    await t.enterText(find.byType(TextField).last, 'a-real-password');
    await press(t, find.text('Save password'));
    expect(location, '/waiting');
    expect(find.text('Your password is set'), findsOneWidget);
  });

  testWidgets('P7 "Forgot password?" needs an email', (t) async {
    await start(t);
    await press(t, find.text('Forgot password?'));
    await press(t, find.text('Send link'));
    expect(t.takeException(), isNull);
    expect(find.text('Enter the clinic email.'), findsOneWidget);
    expect(find.textContaining("you'll get a link"), findsNothing);
    await press(t, find.text('Cancel'));
    expect(t.takeException(), isNull, reason: 'closing the dialog is clean');
  });

  testWidgets('P6 "Forgot password?" without a connection says so', (t) async {
    await start(t, _Offline());
    await press(t, find.text('Forgot password?'));
    await t.enterText(find.byType(TextField).last, 'clinic@alshifa.pk');
    await press(t, find.text('Send link'));
    expect(t.takeException(), isNull);
    expect(find.text(AppException.offline.message), findsOneWidget);
    expect(find.text('Send link'), findsOneWidget, reason: 'the dialog stays, to try again');
  });

  testWidgets('P9 the wizard stops a used email and impossible numbers at their own step', (t) async {
    await start(t);
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    container.read(routerProvider).go('/admin/clinics/new');
    await settle(t);
    Future<void> type(int field, String text) async {
      final f = find.byType(TextFormField).hitTestable().at(field);
      await t.enterText(f, text);
    }

    // Step 1: name, city (filled), area, address, phone, location.
    await type(0, 'Wizard Clinic');
    await type(2, 'Gulberg');
    await type(3, 'MM Alam Road');
    await type(4, '042-3500000');
    await type(5, '31.51, 74.35');
    await press(t, find.textContaining('Next:'));
    await type(0, 'Dr. Owner');
    await type(1, '3001234567');
    await type(2, 'clinic@alshifa.pk');
    await press(t, find.textContaining('Next:'));
    expect(find.text('This email already has an account. Use another one.'), findsOneWidget);
    expect(find.textContaining('Step 2 of 4'), findsOneWidget);

    await type(2, 'fresh@newclinic.pk');
    await press(t, find.textContaining('Next:'));
    expect(find.textContaining('Step 3 of 4'), findsOneWidget);
    await type(0, '999');
    await type(1, '99999999');
    await press(t, find.textContaining('Next:'));
    expect(find.text('Enter 0 to 365 days'), findsOneWidget);
    expect(find.text('Enter Rs 0 to 1,000,000'), findsOneWidget);
    expect(find.textContaining('Step 3 of 4'), findsOneWidget);
  });
}

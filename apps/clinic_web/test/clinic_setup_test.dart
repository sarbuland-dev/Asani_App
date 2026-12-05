// D-76, on demo data: invite → the clinic sets its password → "Create clinic";
// correcting a clinic; the Super Admin's own password.
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/config/env.dart';
import 'package:clinic_web/core/errors/app_exception.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/clinic_repository.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/models.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// With --dart-define=SHOTS_DIR=…, the tests also save screens as PNG files.
const _shots = String.fromEnvironment('SHOTS_DIR');

NewClinicDraft _draft() => NewClinicDraft()
  ..name = 'Wrong Nmae Clinic'
  ..area = 'Gulberg'
  ..address = 'MM Alam Road'
  ..phone = '042-3500000'
  ..location = const GeoPoint(31.51, 74.35)
  ..ownerName = 'Dr. Owner'
  ..ownerPhone = '+923001234567'
  ..email = 'typo@newclinic.pk';

late DemoClinicRepository repo;
late ProviderContainer container;

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> start(WidgetTester t) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  repo = DemoClinicRepository(simulate: false);
  container = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
  addTearDown(() {
    container.dispose();
    repo.dispose();
  });
  await t.pumpWidget(RepaintBoundary(child: UncontrolledProviderScope(container: container, child: const ClinicWebApp())));
  await settle(t);
}

Future<T> real<T>(WidgetTester t, Future<T> Function() job) async {
  final future = job();
  await settle(t);
  return future;
}

Future<void> press(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await settle(t);
  await t.tap(finder);
  await settle(t);
}

Future<void> shot(WidgetTester t, String name) async {
  if (_shots.isEmpty) return;
  await t.runAsync(() async {
    final b = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
    final png = await (await b.toImage()).toByteData(format: ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

String get location => container.read(routerProvider).state.uri.path;

Finder fieldWith(String text) => find.widgetWithText(TextFormField, text);

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await inter.load();
    final icons = File('C:/fluttersdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (_shots.isNotEmpty && icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
    }
  });

  testWidgets('Create clinic works only after the clinic has set its password', (t) async {
    await start(t);
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    final clinic = await real(t, () => repo.createClinic(_draft()));
    expect(clinic.status, ClinicStatus.pending);
    container.read(routerProvider).go('/admin/clinics/${clinic.id}');
    await settle(t);
    await shot(t, 'setup_waiting');
    expect(find.text('Finish setting up this clinic'), findsOneWidget);
    expect(find.text('Waiting for the clinic to set its password'), findsOneWidget);
    expect(find.text('Suspend'), findsNothing);
    expect(find.text('View queue'), findsNothing);

    await press(t, find.widgetWithText(FilledButton, 'Create clinic'));
    expect(find.textContaining('has not set its password yet'), findsOneWidget);
    expect(repo.clinic(clinic.id)!.status, ClinicStatus.pending);

    repo.clinicSetsPassword(clinic.id, 'the-clinic-password');
    await settle(t);
    await press(t, find.text('Check again'));
    expect(find.text('The clinic set its password'), findsOneWidget);
    await shot(t, 'setup_ready');
    await press(t, find.widgetWithText(FilledButton, 'Create clinic'));
    expect(repo.clinic(clinic.id)!.status, ClinicStatus.pilot);
    expect(repo.clinic(clinic.id)!.pilotEndsAt, isNotNull);
    expect(find.text('Finish setting up this clinic'), findsNothing);
  });

  testWidgets('a clinic that logs in early waits, and moves on by itself when created', (t) async {
    await start(t);
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    final clinic = await real(t, () => repo.createClinic(_draft()));
    repo.clinicSetsPassword(clinic.id, 'the-clinic-password');
    await real(t, () => repo.signOut());
    await real(t, () => repo.signIn('typo@newclinic.pk', 'the-clinic-password'));
    await shot(t, 'clinic_waiting');
    expect(location, '/waiting');
    expect(find.text('Your password is set'), findsOneWidget);
    container.read(routerProvider).go('/doctors');
    await settle(t);
    expect(location, '/waiting', reason: 'nothing else is reachable');
    await expectLater(repo.updateClinicSettings(clinic.id, phone: '042-1'), throwsA(isA<AppException>()));
  });

  testWidgets('the Super Admin corrects the details and the login email', (t) async {
    await start(t);
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    final clinic = await real(t, () => repo.createClinic(_draft()));
    container.read(routerProvider).go('/admin/clinics/${clinic.id}');
    await settle(t);
    await press(t, find.text('Edit details').first);
    await shot(t, 'edit_dialog');
    await t.enterText(fieldWith('Wrong Nmae Clinic'), 'Right Name Clinic');
    await t.enterText(fieldWith('typo@newclinic.pk'), 'right@newclinic.pk');
    await press(t, find.text('Save changes'));
    expect(find.text('Change the clinic login?'), findsOneWidget);
    await press(t, find.text('Change email'));
    final saved = repo.clinic(clinic.id)!;
    expect(saved.clinic.name, 'Right Name Clinic');
    expect(saved.email, 'right@newclinic.pk');
    expect(repo.clinicLogin(clinic.id)!.status, LoginStatus.invited);
    expect(saved.status, ClinicStatus.pending);
    expect(find.textContaining('right@newclinic.pk'), findsWidgets);
  });

  testWidgets('the Super Admin changes their password in Settings (12 or more)', (t) async {
    await start(t);
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    container.read(routerProvider).go('/admin/settings');
    await settle(t);
    await t.ensureVisible(find.text('Update password'));
    await settle(t);
    await shot(t, 'admin_password');
    final fields = find.descendant(of: find.ancestor(of: find.text('Update password'), matching: find.byType(Form)).first, matching: find.byType(TextFormField));
    // The first field is the (locked) email.
    await t.enterText(fields.at(1), DemoClinicRepository.demoPassword);
    await t.enterText(fields.at(2), 'short-one');
    await t.enterText(fields.at(3), 'short-one');
    await press(t, find.text('Update password'));
    expect(find.text('At least 12 characters'), findsWidgets);
    await t.enterText(fields.at(2), 'a-much-longer-secret');
    await t.enterText(fields.at(3), 'a-much-longer-secret');
    await press(t, find.text('Update password'));
    await real(t, () => repo.signOut());
    await real(t, () => repo.signIn(Env.adminEmail, 'a-much-longer-secret'));
    expect(repo.currentUser?.role, UserRole.superAdmin);
  });
}

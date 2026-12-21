// D-89, on demo data: the follow-up popup and note, the walk-in follow-up chip, Patients, the date range, the PIN eye, password screens.
import 'dart:io';

import 'package:asani_core/asani_core.dart';
import 'package:clinic_web/core/config/env.dart';
import 'package:clinic_web/core/theme/clinic_theme.dart';
import 'package:clinic_web/features/account/change_password_screen.dart' show ChangePasswordCard;
import 'package:clinic_web/features/doctors/doctors_screen.dart' show toggleDoctorActive;
import 'package:clinic_web/core/widgets/pin_gate.dart';
import 'package:clinic_web/core/widgets/range_dialog.dart';
import 'package:flutter/material.dart';

import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

  testWidgets('D-89 the follow-up question: plain No button, no Enter hint, a red Cancel', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    await press(t, find.text('Next patient'));
    expect(find.textContaining('need a follow-up?'), findsOneWidget);
    expect(find.textContaining('focus starts here'), findsNothing);
    expect(find.text('Enter'), findsNothing);
    final cancel = t.widget<Text>(find.descendant(of: find.widgetWithText(TextButton, 'Cancel'), matching: find.text('Cancel')));
    final color = t.widget<TextButton>(find.widgetWithText(TextButton, 'Cancel')).style?.foregroundColor?.resolve({});
    expect(color, LightColors.danger, reason: 'Cancel is red');
    expect(cancel.data, 'Cancel');
  });

  testWidgets('D-89 a follow-up note can hold several suggestions', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    await press(t, find.text('Next patient'));
    await press(t, find.text('Yes, set follow-up'));
    await t.ensureVisible(find.text('BP check'));
    await t.tap(find.text('Review'));
    await t.tap(find.text('BP check'));
    await t.tap(find.text('Sugar test'));
    await t.pump();
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, 'Review, BP check, Sugar test');
    await t.tap(find.text('BP check')); // a second tap takes it out again
    await t.pump();
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, 'Review, Sugar test');
    await press(t, find.text('Save and call next'));
    final saved = repo.followUps('c_alshifa').where((f) => f.note == 'Review, Sugar test');
    expect(saved, isNotEmpty);
  });

  testWidgets('D-89 the walk-in dialog shows the follow-up of a patient', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    final due = repo.followUps('c_alshifa').firstWhere((f) => f.status == FollowUpStatus.pending);
    final patient = repo.clinicPatient('c_alshifa', due.patientId)!.patient;
    await t.sendKeyEvent(LogicalKeyboardKey.keyW); // the W shortcut opens the walk-in dialog
    await settle(t);
    await t.enterText(find.byType(TextField).first, patient.phone.replaceFirst('+92', ''));
    await settle(t);
    // Today's is lime; a later one says when it is due; an overdue one says it was due.
    expect(find.textContaining(RegExp('Follow-up (today|due|was due)')), findsWidgets, reason: 'reception sees it before the token is made');
  });

  testWidgets('D-89 the Patients page has no Book token button', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    container.read(routerProvider).go('/patients');
    await settle(t);
    final first = repo.followUps('c_alshifa').first;
    container.read(routerProvider).go('/patients/${first.patientId}');
    await settle(t);
    expect(find.text('Book token'), findsNothing);
  });

  testWidgets('D-89 the date range dialog: a quick choice and two taps', (t) async {
    t.view.physicalSize = const Size(1000, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final today = DateTime(2026, 12, 5);
    DateTimeRange? picked;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => picked = await showRangeDialog(context,
                first: DateTime(2026, 1, 1), last: today, initial: DateTimeRange(start: DateTime(2026, 12, 1), end: today), title: 'Dates to export'),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('DATES TO EXPORT'), findsOneWidget);
    expect(find.text('Last 7 days'), findsOneWidget);
    await t.tap(find.text('Last 30 days'));
    await t.pump();
    expect(find.text('30 days'), findsOneWidget);
    await t.tap(find.text('Use these dates'));
    await t.pumpAndSettle();
    expect(picked!.end, today);
    expect(picked!.end.difference(picked!.start).inDays, 29);

    // Two taps: 10 Nov to 12 Nov.
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Previous month'));
    await t.pump();
    await t.tap(find.bySemanticsLabel(RegExp('Tuesday 10 November')));
    await t.pump();
    expect(find.textContaining('pick the last day'), findsOneWidget);
    await t.tap(find.bySemanticsLabel(RegExp('Thursday 12 November')));
    await t.pump();
    expect(find.text('3 days'), findsOneWidget);
  });

  testWidgets('D-89 the manager PIN can be shown or hidden', (t) async {
    final pin = TextEditingController(text: '4821');
    var shown = false;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => Column(children: [
            PinBoxes(controller: pin, label: 'New PIN', reveal: shown),
            PinRevealButton(shown: shown, onChanged: (v) => setState(() => shown = v)),
          ]),
        ),
      ),
    ));
    expect(find.byKey(const ValueKey('pin-dot')), findsNWidgets(4));
    expect(find.text('4'), findsNothing);
    await t.tap(find.text('Show PIN'));
    await t.pump();
    expect([for (final d in ['4', '8', '2', '1']) find.text(d).evaluate().length], [1, 1, 1, 1]);
    expect(find.text('Hide PIN'), findsOneWidget);
    await t.tap(find.text('Hide PIN'));
    await t.pump();
    expect(find.byKey(const ValueKey('pin-dot')), findsNWidgets(4));
  });

  testWidgets('D-89 a new password from a reset email: "set", then log in again', (t) async {
    await start(t);
    await real(t, () => repo.openEmailLink('recovery', 'reset-c_alshifa'));
    await settle(t);
    expect(container.read(routerProvider).state.uri.path, '/set-password');
    await t.enterText(find.byType(TextField).at(0), 'a-new-password-1');
    await t.enterText(find.byType(TextField).at(1), 'a-new-password-1');
    await press(t, find.text('Save password'));
    expect(container.read(routerProvider).state.uri.path, '/password-set');
    expect(find.text('Your new password is set'), findsOneWidget);
    expect(find.text('Log in again with your new password.'), findsOneWidget);
    expect(container.read(currentUserProvider), isNull, reason: 'the browser is signed out');
    await press(t, find.text('Log in'));
    expect(container.read(routerProvider).state.uri.path, '/login');
    // And the new password works.
    await real(t, () => repo.signIn('clinic@alshifa.pk', 'a-new-password-1'));
    await settle(t);
    expect(container.read(routerProvider).state.uri.path, '/queue');
  });

  testWidgets('D-90 Forgot PIN? in Settings asks Asani; the Super Admin sees it and Reset PIN answers it', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    if (!repo.clinicLogin('c_alshifa')!.pinSet) await real(t, () => repo.setPin('1234'));
    container.read(routerProvider).go('/settings');
    await settle(t);
    // Not in Billing (it has its own timer), only here.
    expect(find.text('Forgot PIN?'), findsOneWidget);
    await press(t, find.text('Forgot PIN?'));
    expect(find.text('Ask Asani to reset your PIN?'), findsOneWidget);
    await press(t, find.text('Send request'));
    expect(find.textContaining('Reset requested'), findsOneWidget);
    expect(find.text('Forgot PIN?'), findsNothing, reason: 'once asked, it says what happens next');
    expect(repo.clinicLogin('c_alshifa')!.pinResetRequestedAt, isNotNull);

    // The Super Admin.
    await real(t, () => repo.signOut());
    await real(t, () => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    container.read(routerProvider).go('/admin');
    await settle(t);
    expect(find.text('Manager PIN reset requests'), findsOneWidget);
    expect(find.textContaining('Al-Shifa'), findsWidgets);
    container.read(routerProvider).go('/admin/clinics/c_alshifa');
    await settle(t);
    expect(find.textContaining('Asked to reset the manager PIN'), findsOneWidget);
    await press(t, find.text('Reset PIN'));
    expect(repo.clinicLogin('c_alshifa')!.pinResetRequestedAt, isNull, reason: 'answered');
    expect(repo.clinicLogin('c_alshifa')!.pinSet, isFalse);
    container.read(routerProvider).go('/admin');
    await settle(t);
    expect(find.text('Manager PIN reset requests'), findsNothing);
  });

  testWidgets('D-91 Deactivate AND Reactivate a doctor ask for the manager PIN, every time', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    if (!repo.clinicLogin('c_alshifa')!.pinSet) await real(t, () => repo.setPin('1234'));
    await real(t, () => repo.verifyPin('1234'));
    final id = repo.doctors('c_alshifa').firstWhere((d) => d.active).id;
    Doctor current() => repo.doctors('c_alshifa', includeInactive: true).firstWhere((d) => d.id == id);
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildClinicTheme(),
        home: Consumer(
          builder: (context, ref, _) => Scaffold(body: TextButton(onPressed: () => toggleDoctorActive(context, ref, current()), child: const Text('toggle'))),
        ),
      ),
    ));
    // Deactivate: the PIN is asked although it was unlocked a moment ago.
    await press(t, find.text('toggle'));
    expect(find.text('Manager PIN'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '1234');
    await settle(t);
    await press(t, find.text('Unlock'));
    await press(t, find.text('Deactivate'));
    expect(current().active, isFalse);
    // Reactivate: asks again.
    await press(t, find.text('toggle'));
    expect(find.text('Manager PIN'), findsOneWidget, reason: 'reactivating asks for the PIN as well');
    await t.enterText(find.byType(TextField).last, '1234');
    await settle(t);
    await press(t, find.text('Unlock'));
    expect(current().active, isTrue);
  });

  testWidgets('D-91 every Cancel is red', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    await press(t, find.text('Next patient'));
    await press(t, find.text('Yes, set follow-up'));
    final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
    expect(cancel, findsOneWidget);
    final color = t.widget<OutlinedButton>(cancel).style?.foregroundColor?.resolve({});
    expect(color, LightColors.danger);
    // The shared confirm dialog uses the theme's red too.
    final theme = buildClinicTheme();
    expect(theme.extension<CancelColor>()?.color, LightColors.danger);
  });

  testWidgets('D-91 Change password asks for the manager PIN every time', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    if (!repo.clinicLogin('c_alshifa')!.pinSet) await real(t, () => repo.setPin('1234'));
    await real(t, () => repo.verifyPin('1234')); // unlocked a moment ago
    container.read(routerProvider).go('/settings');
    await settle(t);
    final fields = find.descendant(of: find.byType(ChangePasswordCard), matching: find.byType(TextFormField));
    await t.ensureVisible(find.text('Update password'));
    await settle(t);
    await t.enterText(fields.at(1), DemoClinicRepository.demoPassword);
    await t.enterText(fields.at(2), 'a-brand-new-password');
    await t.enterText(fields.at(3), 'a-brand-new-password');
    await press(t, find.text('Update password'));
    expect(find.text('Manager PIN'), findsWidgets);
    expect(find.text('Unlock'), findsOneWidget, reason: 'the PIN box is open: the password is not changed yet');
  });
}

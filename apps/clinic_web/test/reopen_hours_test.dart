// D-92, on demo data: Reopen session and the clinic hours card in Settings.
import 'dart:io';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/clinic_repository.dart' show SessionAction;
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:flutter/material.dart';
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

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await inter.load();
  });

  testWidgets('D-92 an ended session shows Reopen session; it asks, then the queue runs again', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    final doctor = repo.doctors('c_alshifa').first;
    final today = dayKey(pktNow());
    await real(t, () => repo.session('c_alshifa', doctor.id, SessionAction.start));
    await real(t, () => repo.session('c_alshifa', doctor.id, SessionAction.end));
    await settle(t);
    expect(find.text('Reopen session'), findsOneWidget);
    await press(t, find.text('Reopen session'));
    expect(find.textContaining('Reopen'), findsWidgets);
    final dialog = find.byType(Dialog);
    expect(dialog, findsOneWidget, reason: 'it asks first');
    await t.tap(find.descendant(of: dialog, matching: find.text('Reopen session')));
    await settle(t);
    expect(repo.queueDay('c_alshifa', doctor.id, today).sessionStatus, SessionStatus.running);
    expect(find.text('Reopen session'), findsNothing);
  });

  testWidgets('D-92 Settings has Clinic hours: pick a day, save, patients get the hours', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    container.read(routerProvider).go('/settings');
    await settle(t);
    expect(find.text('Clinic hours'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save hours');
    await t.ensureVisible(save);
    expect(t.widget<FilledButton>(save).onPressed, isNull, reason: 'nothing changed yet');

    await t.tap(find.bySemanticsLabel(RegExp('^Monday')));
    await settle(t);
    await t.tap(find.text('Pick other times'));
    await settle(t);
    await t.tap(find.text('Done'));
    await settle(t);
    await t.ensureVisible(save);
    expect(t.widget<FilledButton>(save).onPressed, isNotNull);
    await t.tap(save);
    await settle(t);
    final hours = repo.clinic('c_alshifa')!.clinic.hours;
    expect(hours['mon'], isNotNull);
    expect(hours['tue'], isNull);
    expect(repo.clinic('c_alshifa')!.clinic.hoursLines.first, startsWith('Mon · '));
  });
}

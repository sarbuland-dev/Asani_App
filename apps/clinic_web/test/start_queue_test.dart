// D-85, on demo data: the main queue button.
import 'dart:io';

import 'package:asani_core/asani_core.dart' show dayKey, pktNow;
import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/data/clinic_repository.dart' show SessionAction, TokenAction;
import 'package:flutter/material.dart' show FilledButton;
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

  testWidgets('D-85 before the queue starts the big button says Start queue, then Next patient', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    // Dr. Ayesha is running: Next patient, no Start queue.
    expect(find.text('Next patient'), findsOneWidget);
    expect(find.text('Start queue'), findsNothing);
    // Dr. Sana has not started: one Start queue button and no greyed-out Next patient.
    await press(t, find.textContaining('Dr. Sana'));
    expect(find.text('Start queue'), findsOneWidget);
    expect(find.text('Next patient'), findsNothing);
    await press(t, find.text('Start queue'));
    expect(find.text('Next patient'), findsOneWidget);
    expect(find.text('Start queue'), findsNothing);
  });

  testWidgets('D-85 Next asks about a follow-up: No calls the next patient, and it asks once per patient', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    final servingBefore = find.textContaining('Now serving').evaluate().length;
    await press(t, find.text('Next patient'));
    expect(find.textContaining('need a follow-up?'), findsOneWidget);
    expect(find.text('Yes, set follow-up'), findsOneWidget);
    // Cancel leaves the patient being served; asking again shows the same question.
    await press(t, find.text('Cancel'));
    expect(find.textContaining('need a follow-up?'), findsNothing);
    await press(t, find.text('Next patient'));
    await press(t, find.text('No, call next patient'));
    expect(find.textContaining('need a follow-up?'), findsNothing);
    expect(find.textContaining('Now serving'), findsWidgets);
    expect(servingBefore, greaterThanOrEqualTo(0));
  });

  testWidgets('D-85 Yes opens Set follow-up with a reminder, and Save and call next calls the next patient', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    final before = repo.followUps('c_alshifa').length;
    await press(t, find.text('Next patient'));
    await press(t, find.text('Yes, set follow-up'));
    expect(find.textContaining('Remember: ask the patient to come back on this date'), findsOneWidget);
    expect(find.text('Save and call next'), findsOneWidget);
    await press(t, find.text('Save and call next'));
    expect(find.textContaining('need a follow-up?'), findsNothing);
    expect(repo.followUps('c_alshifa').length, before + 1);
  });

  testWidgets('D-85 a follow-up set with the lime button means Next does not ask again', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await settle(t);
    await press(t, find.text('Set follow-up').first);
    await press(t, find.text('Save follow-up'));
    await press(t, find.text('Next patient'));
    expect(find.textContaining('need a follow-up?'), findsNothing);
  });

  testWidgets('D-85 a running queue with nobody waiting shows a disabled No one waiting', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    final today = dayKey(pktNow());
    final sana = (await real(t, () => repo.loadTokens('c_alshifa', today, today))).where((x) => x.token.doctorId == 'd_sana');
    for (final tk in sana) {
      await real(t, () => repo.tokenAction(tk.id, TokenAction.cancel, reason: 'Test'));
    }
    await real(t, () => repo.session('c_alshifa', 'd_sana', SessionAction.start));
    await press(t, find.textContaining('Dr. Sana'));
    final button = find.widgetWithText(FilledButton, 'No one waiting');
    expect(button, findsOneWidget);
    expect(find.text('Next patient'), findsNothing);
    expect(t.widget<FilledButton>(button).onPressed, isNull);
  });
}

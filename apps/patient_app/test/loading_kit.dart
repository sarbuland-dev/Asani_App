// Helpers for the loading_*_test.dart files (QA report of 25 Dec 2026).
import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/app.dart';
import 'package:patient_app/core/router/app_router.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

late DemoBackend backend;
late ProviderContainer container;

Future<void> fonts() async => AppText.useGoogleFonts = false;

Future<void> settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> start(WidgetTester t, [List<Override> overrides = const [], Duration? Function(int, Object)? retry]) async {
  t.view.physicalSize = const Size(390, 844) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    SharedPreferences.setMockInitialValues({});
    backend = await DemoBackend.create();
    await backend.update(backend.settings.copyWith(autoAdvanceQueue: false, introSeen: true, primerShown: true, notificationsAllowed: true));
    await backend.sendEmailOtp('demo@asani.pk');
    await backend.verifyEmailOtp('demo@asani.pk', DemoBackend.demoOtp);
    await backend.createProfile(name: 'Ali Raza', age: 34, gender: Gender.male, phone: '3001234567');
  });
  container = ProviderContainer(retry: retry ?? (_, _) => null, overrides: [backendProvider.overrideWithValue(backend), ...overrides]);
  addTearDown(() {
    container.dispose();
    backend.dispose();
  });
  await t.pumpWidget(UncontrolledProviderScope(container: container, child: const AsaniApp()));
  await settle(t);
}

void go(String path) => container.read(routerProvider).go(path);

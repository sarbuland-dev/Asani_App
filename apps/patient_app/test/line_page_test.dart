// Boards P9 and P11 / D-109, D-110: the pressed button waits for the data, then becomes a line that runs to the next page.
import 'dart:async';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/app.dart';
import 'package:patient_app/core/router/app_router.dart';
import 'package:patient_app/core/router/button_loader.dart';
import 'package:patient_app/core/router/line_page.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DemoBackend backend;
  late ProviderContainer container;
  setUpAll(() => AppText.useGoogleFonts = false);

  Future<void> settle(WidgetTester t, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester t, {Stream<Clinic?> Function()? clinic}) async {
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
    container = ProviderContainer(retry: (_, _) => null, overrides: [
      backendProvider.overrideWithValue(backend),
      if (clinic != null) clinicProvider.overrideWith((ref, id) => clinic()),
    ]);
    addTearDown(() {
      container.dispose();
      backend.dispose();
    });
    await t.pumpWidget(UncontrolledProviderScope(container: container, child: const AsaniApp()));
    await settle(t);
  }

  String at() => container.read(routerProvider).state.matchedLocation;
  LineRoute<dynamic> route(WidgetTester t, Finder f) => ModalRoute.of(t.element(f))! as LineRoute;

  testWidgets('a pressed button gives the line its start; Back plays it in reverse and leaves nothing held', (t) async {
    await start(t);
    await t.tap(find.text('Search by clinic'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(at(), '/search');
    final field = find.byType(TextField).last;
    expect(route(t, field).origin, isNotNull);
    expect(route(t, field).animation!.isCompleted, isFalse, reason: 'the line is still on its way');
    expect(AsaniPageTransitionsBuilder.hold, 1);
    await settle(t);
    expect(AsaniPageTransitionsBuilder.hold, 0);

    // Back in the middle of nothing special, then Back while the next page is still opening.
    container.read(routerProvider).pop();
    await settle(t);
    expect(at(), '/home');
    expect(AsaniPageTransitionsBuilder.hold, 0);
    await t.tap(find.text('Search by doctor'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    container.read(routerProvider).pop();
    await settle(t);
    expect(at(), '/home');
    expect(AsaniPageTransitionsBuilder.hold, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('opened by itself (a notification, a link) there is no line', (t) async {
    await start(t);
    container.read(routerProvider).push('/search');
    await settle(t, 3);
    expect(route(t, find.byType(TextField).last).origin, isNull);
    await settle(t);
    expect(AsaniPageTransitionsBuilder.hold, 0);
  });

  testWidgets('with "Remove animations" on there is no line', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(t);
    await t.tap(find.text('Search by clinic'));
    await settle(t, 3);
    expect(at(), '/search');
    expect(route(t, find.byType(TextField).last).origin, isNull);
  });

  Future<Finder> pressView(WidgetTester t) async {
    container.read(routerProvider).go('/search');
    await settle(t);
    final view = find.textContaining('View').first;
    await t.tap(view);
    await t.pump();
    await settle(t, 4);
    return view;
  }

  testWidgets('no data yet: the loader is in the button and the old page stays; the page opens when the data is here', (t) async {
    final data = StreamController<Clinic?>.broadcast();
    addTearDown(data.close);
    await start(t, clinic: () => data.stream);
    final view = await pressView(t);
    expect(find.byType(ButtonLoader), findsOneWidget);
    expect(view.hitTestable(), findsNothing, reason: 'cannot be pressed twice');
    await settle(t, 20);
    final ctx = t.element(find.byType(LoadingScreen, skipOffstage: false));
    expect(ModalRoute.of(ctx)!.animation!.value, 0, reason: 'the line has not left yet');

    data.add(await t.runAsync<Clinic?>(() => backend.watchClinic('c_alshifa').first));
    await settle(t, 4);
    expect(find.byType(ButtonLoader), findsNothing);
    await settle(t);
    expect(find.text('Choose a doctor'), findsOneWidget);
    expect(AsaniPageTransitionsBuilder.hold, 0);
  });

  testWidgets('Back stops the wait', (t) async {
    final data = StreamController<Clinic?>.broadcast();
    addTearDown(data.close);
    await start(t, clinic: () => data.stream);
    final view = await pressView(t);
    await t.binding.handlePopRoute();
    await settle(t, 5);
    expect(find.byType(ButtonLoader), findsNothing);
    expect(view.hitTestable(), findsOneWidget);
    expect(AsaniPageTransitionsBuilder.hold, 0);
  });

  testWidgets('it failed: the button comes back with the reason, and the next press loads again', (t) async {
    var tries = 0;
    await start(t, clinic: () {
      tries++;
      return Stream.error(Exception('no internet'));
    });
    final view = await pressView(t);
    await settle(t, 5);
    expect(find.byType(ButtonProblem), findsOneWidget);
    expect(view.hitTestable(), findsOneWidget, reason: 'the old page is back');
    expect(AsaniPageTransitionsBuilder.hold, 0);
    final before = tries;
    await t.tap(view);
    await settle(t, 1);
    expect(tries, greaterThanOrEqualTo(before));
    await settle(t, 80);
    expect(find.byType(ButtonProblem), findsNothing, reason: 'goes away by itself');
  });

  testWidgets('no answer for 15 seconds counts as failed', (t) async {
    final data = StreamController<Clinic?>.broadcast();
    addTearDown(data.close);
    await start(t, clinic: () => data.stream);
    await pressView(t);
    await settle(t, 155);
    expect(find.textContaining('taking longer than usual'), findsOneWidget);
    await settle(t, 70);
  });
}

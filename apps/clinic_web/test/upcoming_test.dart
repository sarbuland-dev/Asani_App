// Boards W-26 and W-26b (D-86): Upcoming bookings.
import 'dart:io';

import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:asani_core/asani_core.dart' show pktNow;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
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

  testWidgets('Upcoming bookings shows the day pills, the two charts and the bookings of the picked day', (t) async {
    await start(t);
    await real(t, () => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    container.read(routerProvider).go('/upcoming');
    await settle(t);
    expect(find.text('Upcoming bookings'), findsWidgets);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('Bookings per day'), findsOneWidget);
    expect(find.textContaining('Follow-ups on '), findsOneWidget);
    expect(find.text('View only. To check a patient in, use the token code on the day itself.'), findsOneWidget);
    // A day with nothing booked shows the empty card instead of the charts.
    final empty = DateFormat('EEE d MMM').format(pktNow().add(const Duration(days: 5)));
    await press(t, find.text(empty));
    expect(find.text('No bookings yet'), findsOneWidget);
    expect(find.text('Bookings per day'), findsNothing);
  });
}

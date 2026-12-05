// D-93, on demo data: the Super Admin's Notifications page, the sidebar badge, the toast and read-on-open.
import 'dart:io';

import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/config/env.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/features/shell/notification_toasts.dart';
import 'package:clinic_web/data/models.dart';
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
  final signIn = repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword);
  await settle(t);
  await signIn;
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

  testWidgets('D-93 the sidebar has Notifications with the unread count', (t) async {
    await start(t);
    expect(find.text('Notifications'), findsOneWidget);
    expect(container.read(unreadNotificationsProvider), 4);
    expect(find.byType(NotificationBadge), findsOneWidget);
    expect(find.descendant(of: find.byType(NotificationBadge), matching: find.text('4')), findsOneWidget);
  });

  testWidgets('D-93 the page groups notifications, filters them and marks all read', (t) async {
    await start(t);
    container.read(routerProvider).go('/admin/notifications');
    await settle(t);
    expect(find.text('A notification is marked read when you open the clinic.'), findsOneWidget);
    expect(find.text('Open clinic and reset PIN'), findsOneWidget);
    expect(find.textContaining('PIN reset done'), findsOneWidget);

    await t.tap(find.widgetWithText(InkWell, 'Unread').first);
    await settle(t);
    expect(find.textContaining('9 days overdue', findRichText: true), findsOneWidget);
    expect(find.textContaining('8 days overdue', findRichText: true), findsNothing, reason: 'that one is already read');

    await t.tap(find.text('Mark all as read'));
    await settle(t);
    expect(container.read(unreadNotificationsProvider), 0);
  });

  testWidgets('D-93 opening a notification opens the clinic and marks it read', (t) async {
    await start(t);
    container.read(routerProvider).go('/admin/notifications');
    await settle(t);
    final before = container.read(unreadNotificationsProvider);
    await t.tap(find.text('Open clinic and reset PIN'));
    await settle(t);
    expect(find.text('Clinic detail'), findsOneWidget);
    expect(container.read(unreadNotificationsProvider), before - 1);
    expect(find.textContaining('Notifications ('), findsOneWidget, reason: 'the way back shows what is left');
  });

  testWidgets('D-93 a new notification shows a toast that opens the clinic', (t) async {
    await start(t);
    // Another request arrives while the admin is signed in.
    repo.pushNotification(NotificationKind.paymentOverdue, 'c_dha', 'payment is 2 days overdue.');
    await settle(t);
    expect(find.text('View'), findsOneWidget);
    await t.tap(find.text('View').first);
    await settle(t);
    expect(find.text('Clinic detail'), findsOneWidget);
  });
}

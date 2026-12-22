// The Tokens tab, Account panels and mobile number panel (boards P14, P15, P10; D-70).
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/app.dart';
import 'package:patient_app/core/router/app_router.dart';
import 'package:patient_app/core/utils/launch.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/features/tokens/active_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// With --dart-define=SHOTS_DIR=…, the tests also save screens as PNG files.
const _shots = String.fromEnvironment('SHOTS_DIR');

late DemoBackend backend;
late ProviderContainer container;

Future<void> settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Signed-in demo account on a 390x844 phone with a 44 dp status bar.
Future<void> start(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844) * 2;
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 88);
  t.view.viewPadding = const FakeViewPadding(top: 88);
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    SharedPreferences.setMockInitialValues({});
    backend = await DemoBackend.create();
    await backend.update(backend.settings.copyWith(autoAdvanceQueue: false, introSeen: true, primerShown: true, notificationsAllowed: true));
  });
  container = ProviderContainer(retry: (_, _) => null, overrides: [backendProvider.overrideWithValue(backend)]);
  addTearDown(() {
    container.dispose();
    backend.dispose();
  });
  await t.pumpWidget(RepaintBoundary(child: UncontrolledProviderScope(container: container, child: const AsaniApp())));
  await settle(t);
  await t.runAsync(() async {
    await backend.sendEmailOtp('demo@asani.pk');
    await backend.verifyEmailOtp('demo@asani.pk', DemoBackend.demoOtp);
    await backend.createProfile(name: 'Ali Raza', age: 34, gender: Gender.male, phone: '3001234567');
  });
  await settle(t);
}

Future<void> go(WidgetTester t, String path) async {
  container.read(routerProvider).go(path);
  await settle(t);
}

Future<void> shot(WidgetTester t, String name) async {
  if (_shots.isEmpty) return;
  await t.runAsync(() async {
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
    final image = await boundary.toImage();
    final png = await image.toByteData(format: ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

// Dr. Hina Shah sits every day, so a token for tomorrow works on any weekday (Dr. Ayesha is off on Sundays).
String _tomorrow() => dayKey(DateTime.now().add(const Duration(days: 1)));

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final text = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      text.addFont(Future.value(ByteData.sublistView(File('assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await text.load();
    final icons = File('C:/fluttersdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (_shots.isNotEmpty && icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
    }
  });

  testWidgets('P14 a running queue gets the ring card with bubbles; other tokens are slim rows', (t) async {
    await start(t);
    await t.runAsync(() async {
      final people = await backend.watchMyPatients().first;
      await backend.bookToken(clinicId: 'c_dha', doctorId: 'd_bilal', patientId: people.first.id, date: dayKey(DateTime.now()));
      final other = people.firstWhere((p) => p.name == 'Shazia Begum');
      await backend.bookToken(clinicId: 'c_dha', doctorId: 'd_hina', patientId: other.id, date: _tomorrow());
      await backend.advanceQueue('d_bilal');
    });
    await go(t, '/tokens');
    await settle(t, 30);
    await shot(t, 'tokens_active');
    expect(find.byType(QueueRingCard), findsOneWidget);
    expect(find.text('YOUR TOKEN'), findsOneWidget);
    expect(find.text('Live now'), findsOneWidget);
    expect(find.text('You'), findsOneWidget, reason: 'the queue bubbles');
    expect(find.text('Booked'), findsOneWidget, reason: "tomorrow's token is a slim row");
    await go(t, '/home');
  });

  testWidgets('P14 a token for another day gets the big card without bubbles', (t) async {
    await start(t);
    await t.runAsync(() async {
      final self = (await backend.watchMyPatients().first).first;
      await backend.bookToken(clinicId: 'c_dha', doctorId: 'd_hina', patientId: self.id, date: _tomorrow());
    });
    await go(t, '/tokens');
    await settle(t, 30);
    await shot(t, 'tokens_tomorrow');
    expect(find.byType(QueueRingCard), findsOneWidget);
    expect(find.textContaining('Tomorrow'), findsWidgets);
    expect(find.text('You'), findsNothing);
    expect(find.text('Live now'), findsNothing);
    await go(t, '/home');
  });

  testWidgets('P14 the empty screens; Active offers both searches', (t) async {
    await start(t);
    await go(t, '/tokens');
    await shot(t, 'tokens_empty');
    expect(find.text('No active tokens'), findsOneWidget);
    expect(find.text('Find a clinic'), findsOneWidget);
    await t.tap(find.text('Search by doctor ›'));
    await settle(t);
    expect(find.text('Search by doctor'), findsOneWidget);
    await go(t, '/home');
  });

  testWidgets('P15 Account: new rows, summaries in panels, and Delete needs DELETE typed', (t) async {
    await start(t);
    await go(t, '/account');
    await shot(t, 'account');
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Queue alerts'), findsNothing);
    expect(find.text('Contact support'), findsOneWidget);
    expect(AppLinks.support.toString(), startsWith('mailto:asanisupport@gmail.com?subject='));

    Future<void> openPanel(String row) async {
      await t.ensureVisible(find.text(row));
      await settle(t, 5);
      await t.tap(find.text(row));
      await settle(t);
    }

    await openPanel('Privacy Policy');
    await shot(t, 'privacy');
    expect(find.text('Your privacy'), findsOneWidget);
    expect(find.text('Read the full Privacy Policy'), findsOneWidget);
    await t.tap(find.text('Got it'));
    await settle(t);

    await openPanel('Terms');
    await shot(t, 'terms');
    expect(find.text('Using Asani'), findsOneWidget);
    expect(find.text('Read the full Terms'), findsOneWidget);
    await t.tap(find.text('Got it'));
    await settle(t);

    await openPanel('Log out');
    await shot(t, 'logout');
    expect(find.text('Log out?'), findsOneWidget);
    await t.tap(find.text('Stay signed in'));
    await settle(t);

    await openPanel('Delete account');
    await shot(t, 'delete_off');
    final button = find.widgetWithText(FilledButton, 'Delete my account');
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'DELETE');
    await settle(t, 5);
    await shot(t, 'delete_on');
    expect(t.widget<FilledButton>(button).onPressed, isNotNull);
    await t.ensureVisible(find.text('Keep my account'));
    await settle(t, 5);
    await t.tap(find.text('Keep my account'));
    await settle(t);
    expect(find.text('Delete your account?'), findsNothing);
  });

  testWidgets('P10 the mobile number panel saves only a full mobile number', (t) async {
    await start(t);
    await go(t, '/account');
    await t.tap(find.text('Edit'));
    await settle(t);
    final save = find.widgetWithText(FilledButton, 'Save number');
    await t.enterText(find.byType(TextField), '30076543');
    await settle(t, 5);
    await shot(t, 'phone_8');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    // A pasted "0300…" is cleaned to the ten local digits.
    await t.enterText(find.byType(TextField), '03007654321');
    await settle(t, 5);
    expect(t.widget<FilledButton>(save).onPressed, isNotNull);
    await t.ensureVisible(save);
    await t.tap(save);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await settle(t);
    expect(find.text('Mobile number updated.'), findsOneWidget);
    expect(find.text('+92 300 7654321'), findsOneWidget);
  });

  testWidgets('D-107 a first open is light even on a dark phone, with no System option', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(t);
    await go(t, '/account');
    expect(AppColors.dark, isFalse);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('System'), findsNothing);
  });
}

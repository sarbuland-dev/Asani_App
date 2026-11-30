// D-77: no admin button on the login page. /admin asks only for the password.
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/app.dart';
import 'package:clinic_web/core/config/env.dart';
import 'package:clinic_web/core/router/app_router.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// With --dart-define=SHOTS_DIR=…, the test also saves the cards as PNG files.
const _shots = String.fromEnvironment('SHOTS_DIR');

void main() {
  testWidgets('the clinic login has no admin button; /admin asks only for the password', (t) async {
    AppText.useGoogleFonts = false;
    // The app's own font: the test font is much wider and does not fit the card.
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await inter.load();
    final icons = File('C:/fluttersdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (_shots.isNotEmpty && icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
    }
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = DemoClinicRepository(simulate: false);
    final container = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
    addTearDown(() {
      container.dispose();
      repo.dispose();
    });
    await t.pumpWidget(RepaintBoundary(child: UncontrolledProviderScope(container: container, child: const ClinicWebApp())));

    Future<void> settle() async {
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      if (_shots.isEmpty) return;
      await t.runAsync(() async {
        final b = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
        final png = await (await b.toImage()).toByteData(format: ImageByteFormat.png);
        File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    Future<void> go(String path) async {
      container.read(routerProvider).go(path);
      await settle();
    }

    String location() => container.read(routerProvider).state.uri.path;
    Future<void> submit() async {
      final button = find.widgetWithText(FilledButton, 'Log in');
      await t.ensureVisible(button);
      await t.tap(button);
      await settle();
    }

    await settle();
    await shot('login_clinic');
    expect(location(), '/login');
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.textContaining('Admin'), findsNothing, reason: 'nothing on the clinic login points to the admin');

    await go('/admin');
    await shot('login_admin');
    expect(location(), '/admin/login');
    expect(find.byType(TextFormField), findsOneWidget, reason: 'password only');
    expect(find.text('Clinic email'), findsNothing);
    expect(find.text('Forgot password?'), findsOneWidget);

    await t.enterText(find.byType(TextFormField), 'not-the-password');
    await submit();
    expect(find.text('Wrong password.'), findsOneWidget);
    expect(repo.currentUser, isNull);

    // A deeper admin address also asks first.
    await go('/admin/clinics');
    expect(location(), '/admin/login');

    await t.enterText(find.byType(TextFormField), DemoClinicRepository.demoPassword);
    await submit();
    expect(repo.currentUser?.email, Env.adminEmail);
    expect(location(), '/admin');

    // Logging out returns to the admin login, and a clinic can never open /admin.
    final out = repo.signOut();
    await settle();
    await out;
    expect(location(), '/admin/login');
    await go('/login');
    final signIn = repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword);
    await settle();
    await signIn;
    await go('/admin');
    expect(location(), '/queue');
    final done = repo.signOut();
    await settle();
    await done;
  });
}

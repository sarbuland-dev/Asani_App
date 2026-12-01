// D-82, on demo data: the Super Admin sees a clinic's password reset request, and that it was finished.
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

const _shots = String.fromEnvironment('SHOTS_DIR');

void main() {
  testWidgets('a reset request shows on the dashboard and clinic page until the password is saved', (t) async {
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
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = DemoClinicRepository(simulate: false);
    final container = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
    addTearDown(() {
      container.dispose();
      repo.dispose();
    });
    await t.pumpWidget(RepaintBoundary(child: UncontrolledProviderScope(container: container, child: const ClinicWebApp())));

    Future<T> run<T>(Future<T> Function() job) async {
      final future = job();
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      return future;
    }

    Future<void> go(String path) => run(() async => container.read(routerProvider).go(path));

    Future<void> shot(String name) async {
      if (_shots.isEmpty) return;
      await t.runAsync(() async {
        final b = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
        final png = await (await b.toImage()).toByteData(format: ImageByteFormat.png);
        File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    // Signed out: the clinic asks. An unknown address records nothing.
    await run(() => repo.sendPasswordReset('nobody@nowhere.pk'));
    await run(() => repo.sendPasswordReset('Clinic@AlShifa.pk'));

    await run(() => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));
    await go('/admin');
    await shot('reset_dashboard');
    expect(find.text('Password reset requests'), findsOneWidget);
    expect(repo.activity().where((a) => a.action == 'asked for a password reset'), hasLength(1));

    await go('/admin/clinics/c_alshifa');
    await shot('reset_clinic');
    expect(find.textContaining('Asked for a password reset'), findsOneWidget);

    // The clinic saves a new password.
    await run(() => repo.signOut());
    await run(() => repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword));
    await run(() => repo.setNewPassword('a-brand-new-password'));
    await run(() => repo.signOut());
    await run(() => repo.signIn(Env.adminEmail, DemoClinicRepository.demoPassword));

    await go('/admin');
    expect(find.text('Password reset requests'), findsNothing);
    expect(repo.activity().first.action == 'set a new password' || repo.activity().any((a) => a.action == 'set a new password'), isTrue);
    await go('/admin/clinics/c_alshifa');
    expect(find.textContaining('Asked for a password reset'), findsNothing);
  });
}

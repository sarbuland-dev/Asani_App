// Every main screen, for screen readers and small fingers (QA A3 and DESIGN's
// 48 dp rule): each button has a name, can be pressed by a screen reader and is
// at least 48 dp. Text contrast is not checked here: the framework check reads
// thin test-rendered text as paler than it is.
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/app.dart';
import 'package:patient_app/core/router/app_router.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final text = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      text.addFont(Future.value(ByteData.sublistView(File('assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await text.load();
  });

  testWidgets('every button has a name, works with a screen reader and is 48 dp', (t) async {
    final problems = <String>[];
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 88);
    t.view.viewPadding = const FakeViewPadding(top: 88);
    addTearDown(t.view.reset);
    late DemoBackend backend;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      backend = await DemoBackend.create();
      await backend.update(backend.settings.copyWith(autoAdvanceQueue: false, introSeen: true, primerShown: true, notificationsAllowed: true));
    });
    Token? fake;
    final container = ProviderContainer(retry: (_, _) => null, overrides: [
      backendProvider.overrideWithValue(backend),
      tokenProvider.overrideWith(
          (ref, id) => fake != null && fake.id == id ? Stream.value(fake) : ref.watch(tokenRepositoryProvider).watchToken(id)),
    ]);
    final handle = t.ensureSemantics();
    await t.pumpWidget(UncontrolledProviderScope(container: container, child: const AsaniApp()));
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> check(String screen) async {
      for (final (name, g) in <(String, AccessibilityGuideline)>[
        ('tap48', androidTapTargetGuideline),
        ('label', labeledTapTargetGuideline),
      ]) {
        final r = await g.evaluate(t);
        if (!r.passed) problems.add('$screen [$name]\n${r.reason}');
      }
      // A button that a screen reader announces but cannot press.
      final dead = find.semantics.byPredicate((n) {
        final data = n.getSemanticsData();
        return data.flagsCollection.isButton &&
            data.flagsCollection.isEnabled != Tristate.isFalse &&
            !data.hasAction(SemanticsAction.tap) &&
            !n.isInvisible;
      });
      for (final n in dead.evaluate()) {
        problems.add('$screen [no tap action] "${n.label}"');
      }
    }

    Future<void> at(String name, String path) async {
      container.read(routerProvider).go('/home');
      await settle();
      container.read(routerProvider).go(path);
      await settle();
      scaffoldMessengerKey.currentState?.removeCurrentSnackBar();
      await settle();
      await check(name);
    }

    await settle();
    await check('email');
    await t.runAsync(() async {
      await backend.sendEmailOtp('demo@asani.pk');
    });
    await settle();
    await check('otp');
    await t.runAsync(() async {
      await backend.verifyEmailOtp('demo@asani.pk', DemoBackend.demoOtp);
    });
    await settle();
    await check('profile');
    late Token base;
    await t.runAsync(() async {
      await backend.createProfile(name: 'Ali Raza', age: 34, gender: Gender.male, phone: '3001234567');
      final self = (await backend.watchMyPatients().first).first;
      base = await backend.bookToken(clinicId: 'c_alshifa', doctorId: 'd_ayesha', patientId: self.id, date: dayKey(DateTime.now()));
    });
    await settle();
    for (final (n, p) in [
      ('home', '/home'), ('tokens', '/tokens'), ('family', '/family'), ('account', '/account'),
      ('search', '/search'), ('doctors', '/search?tab=doctors'), ('doctor_list', '/search?tab=doctors&speciality=generalPhysician'),
      ('clinic', '/clinic/c_alshifa'), ('doctor', '/doctor/c_alshifa/d_ayesha'), ('booking', '/book/c_alshifa/d_sana'),
      ('booked', '/booked/${base.id}'), ('token', '/token/${base.id}'), ('slip', '/token/${base.id}/slip'),
      ('family_new', '/family/new'), ('inbox', '/inbox'),
    ]) {
      await at(n, p);
    }
    final now = DateTime.now();
    for (final (name, tk) in <(String, Token)>[
      ('skipped', base.copyWith(status: TokenStatus.skipped)),
      ('on_hold', base.copyWith(status: TokenStatus.onHold)),
      ('next_up', base.copyWith(status: TokenStatus.arrived, priorityAt: now)),
      ('no_show', base.copyWith(status: TokenStatus.noShow)),
      ('cancelled', base.copyWith(status: TokenStatus.cancelled, cancelledBy: 'clinic', cancelledAt: now)),
    ]) {
      fake = tk;
      container.invalidate(tokenProvider);
      await at(name, '/token/${base.id}');
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
    handle.dispose();
    container.dispose();
    backend.dispose();
  });
}

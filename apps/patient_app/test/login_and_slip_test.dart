// D-72: Verify only on the button, with a spinner until the next page, and
// Share / Save on the "Token booked" page without leaving it.
import 'dart:async';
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
import 'package:patient_app/core/utils/slip_saver.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/data/repositories/repositories.dart';
import 'package:patient_app/features/token/slip_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// With --dart-define=SHOTS_DIR=…, the tests also save screens as PNG files.
const _shots = String.fromEnvironment('SHOTS_DIR');

late DemoBackend backend;
late ProviderContainer container;

/// A login whose account loads only when the test says so, like a slow network.
class _SlowAuth implements AuthRepository {
  final _states = StreamController<AuthState>.broadcast();
  AuthState _current = const AuthState(AuthStatus.codeSent, pendingEmail: 'ali@example.com');
  int verifyCalls = 0;

  void emit(AuthState s) {
    _current = s;
    _states.add(s);
  }

  @override
  AuthState get current => _current;

  @override
  Stream<AuthState> watchAuth() async* {
    yield _current;
    yield* _states.stream;
  }

  @override
  Future<void> verifyEmailOtp(String email, String code) async => verifyCalls++;

  @override
  void cancelLogin() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> startApp(WidgetTester t, {AuthRepository? auth, List<String>? saved, List<String>? shared}) async {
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
  container = ProviderContainer(retry: (_, _) => null, overrides: [
    backendProvider.overrideWithValue(backend),
    if (auth != null) authRepositoryProvider.overrideWithValue(auth),
    if (saved != null) saveImageProvider.overrideWithValue((png, name) async => saved.add('$name ${png.length > 1000}')),
    if (shared != null)
      shareSlipProvider.overrideWithValue((png, text, file) async {
        shared.add('$file ${(png?.length ?? 0) > 1000}');
        if (_shots.isNotEmpty && png != null) File('$_shots/shared_slip.png').writeAsBytesSync(png);
      }),
  ]);
  addTearDown(() {
    container.dispose();
    backend.dispose();
  });
  await t.pumpWidget(RepaintBoundary(child: UncontrolledProviderScope(container: container, child: const AsaniApp())));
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

/// Making the slip picture takes real time as well as frames.
Future<void> waitFor(WidgetTester t, List<String> list) async {
  for (var i = 0; i < 30 && list.isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 100));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  }
  await settle(t, 5);
}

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

  testWidgets('the code is checked only on Verify, and the button turns until the next page', (t) async {
    final auth = _SlowAuth();
    await startApp(t, auth: auth);
    await t.enterText(find.byType(TextField), '123456');
    await settle(t);
    expect(auth.verifyCalls, 0, reason: 'no auto-submit on the 6th digit');

    await t.tap(find.text('Verify'));
    await settle(t, 5);
    await shot(t, 'otp_verifying');
    expect(auth.verifyCalls, 1);
    expect(find.byType(ButtonSpinner), findsOneWidget);

    // The code was accepted but the account is still loading.
    await settle(t, 30);
    expect(find.byType(ButtonSpinner), findsOneWidget, reason: 'no still screen while waiting');
    await t.tap(find.byType(ButtonSpinner));
    await settle(t, 5);
    expect(auth.verifyCalls, 1, reason: 'a second press does nothing');

    await settle(t, 60);
    await shot(t, 'otp_slow');
    expect(find.textContaining('taking longer than usual'), findsOneWidget);

    auth.emit(const AuthState(AuthStatus.needsProfile, user: null));
    await settle(t);
    expect(container.read(routerProvider).state.matchedLocation, '/login/profile');
  });

  testWidgets('a refused login stops the spinner and says why', (t) async {
    final auth = _SlowAuth();
    await startApp(t, auth: auth);
    await t.enterText(find.byType(TextField), '123456');
    await settle(t, 5);
    await t.tap(find.text('Verify'));
    await settle(t, 5);
    // A new object, as the real repository emits.
    final again = 'ali@example.com';
    auth.emit(AuthState(AuthStatus.codeSent, pendingEmail: again));
    await settle(t, 40); // the line runs back first
    expect(find.byType(ButtonSpinner), findsNothing);
    expect(find.textContaining("can't be used"), findsOneWidget);
  });

  testWidgets('Token booked: download saves and Share opens the share options on the same page', (t) async {
    final saved = <String>[];
    final shared = <String>[];
    await startApp(t, saved: saved, shared: shared);
    await t.runAsync(() async {
      await backend.sendEmailOtp('demo@asani.pk');
      await backend.verifyEmailOtp('demo@asani.pk', DemoBackend.demoOtp);
      await backend.createProfile(name: 'Ali Raza', age: 34, gender: Gender.male, phone: '3001234567');
    });
    await settle(t);
    final router = container.read(routerProvider);
    router.go('/book/c_alshifa/d_sana');
    await settle(t, 30);
    for (final next in ['Continue', 'Continue', 'Confirm booking']) {
      await t.tap(find.text(next));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(t, 40);
    }
    await shot(t, 'booked');

    await t.tap(find.bySemanticsLabel('Save slip'));
    await waitFor(t, saved);
    expect(saved.single, allOf(startsWith('asani-token-'), endsWith('true')));
    expect(find.text('Slip saved to your gallery.'), findsOneWidget);
    expect(router.state.matchedLocation, '/book/c_alshifa/d_sana');

    await shot(t, 'booked_saved');

    // The message covers the bottom buttons until it leaves.
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    await t.tap(find.text('Share slip'));
    await waitFor(t, shared);
    expect(shared.single, allOf(startsWith('asani-token-'), endsWith('.png true')));
    expect(router.state.matchedLocation, '/book/c_alshifa/d_sana');
    expect(find.text('Track token'), findsOneWidget);
    expect(find.text('Asani token slip'), findsNothing, reason: 'the hidden slip used for the picture is removed');
  });
}

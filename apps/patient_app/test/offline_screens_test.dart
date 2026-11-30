// D-74, board P16: the saved copy of today's and upcoming tokens, and the
// screens shown on opening the app without internet.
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
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/offline_store.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/data/repositories/repositories.dart';
import 'package:patient_app/features/offline/offline_parts.dart';
import 'package:patient_app/features/token/slip_actions.dart';
import 'package:patient_app/features/token/slip_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// With --dart-define=SHOTS_DIR=…, the tests also save screens as PNG files.
const _shots = String.fromEnvironment('SHOTS_DIR');

class _OfflineAuth implements AuthRepository {
  final _states = StreamController<AuthState>.broadcast();
  AuthState _current = const AuthState(AuthStatus.offline, offlineUid: 'u1');
  int tries = 0;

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
  Future<void> retryAccount() async => tries++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

late DemoBackend backend;
late ProviderContainer container;

Future<void> settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

SlipData _slip(String id, String label, int daysFromToday, String name, String relation, {bool self = false}) => SlipData(
      tokenId: id,
      label: label,
      date: dayKey(pktNow().add(Duration(days: daysFromToday))),
      bookedAt: DateTime(2026, 11, 30, 15, 10),
      patientName: name,
      relation: relation,
      isSelf: self,
      age: 34,
      gender: 'M',
      doctorName: self ? 'Dr. Ayesha Malik' : 'Dr. Bilal',
      clinicName: self ? 'Al-Shifa Clinic' : 'DHA Family Clinic',
      clinicAddress: 'Main Boulevard, Johar Town',
      session: self ? '7:00 PM – 11:59 PM' : '10:00 AM – 2:00 PM',
    );

Future<void> startApp(WidgetTester t,
    {AuthRepository? auth, List<SlipData>? savedSlips, List<String>? shared, Size size = const Size(390, 844)}) async {
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 88);
  t.view.viewPadding = const FakeViewPadding(top: 88);
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    SharedPreferences.setMockInitialValues({});
    backend = await DemoBackend.create();
    await backend.update(backend.settings.copyWith(autoAdvanceQueue: false, introSeen: true, primerShown: true, notificationsAllowed: true));
    if (savedSlips != null) {
      await OfflineStore().save(SavedTokens(uid: 'u1', updatedAt: DateTime.now(), slips: savedSlips));
    }
  });
  container = ProviderContainer(retry: (_, _) => null, overrides: [
    backendProvider.overrideWithValue(backend),
    if (auth != null) authRepositoryProvider.overrideWithValue(auth),
    if (shared != null) shareSlipProvider.overrideWithValue((png, text, file) async => shared.add('$file ${(png?.length ?? 0) > 1000}')),
  ]);
  addTearDown(() {
    container.dispose();
    backend.dispose();
  });
  await t.pumpWidget(RepaintBoundary(child: UncontrolledProviderScope(container: container, child: const AsaniApp())));
  await settle(t, 30);
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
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

String get _location => container.read(routerProvider).state.matchedLocation;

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

  testWidgets("a signed-in app keeps today's and upcoming tokens, and log out removes them", (t) async {
    await startApp(t);
    late String uid;
    late Token today;
    await t.runAsync(() async {
      await backend.sendEmailOtp('demo@asani.pk');
      await backend.verifyEmailOtp('demo@asani.pk', DemoBackend.demoOtp);
      await backend.createProfile(name: 'Ali Raza', age: 34, gender: Gender.male, phone: '3001234567');
      uid = backend.current.user!.uid;
      final self = (await backend.watchMyPatients().first).first;
      today = await backend.bookToken(clinicId: 'c_alshifa', doctorId: 'd_ayesha', patientId: self.id, date: dayKey(DateTime.now()));
    });

    Future<SavedTokens?> read() async {
      await settle(t);
      return t.runAsync<SavedTokens?>(() => OfflineStore().load(uid));
    }

    var saved = await read();
    expect(saved, isNotNull);
    expect(saved!.slips.map((s) => s.tokenId), contains(today.id));
    final mine = saved.slips.firstWhere((s) => s.tokenId == today.id);
    expect(mine.clinicName, 'Al-Shifa Clinic');
    expect(mine.patientLine, startsWith('Ali Raza'));
    expect(await t.runAsync<SavedTokens?>(() => OfflineStore().load('someone-else')), isNull, reason: "another account never sees it");

    // A finished token leaves the copy; past visits are not kept.
    await t.runAsync(() => backend.cancelToken(today.id));
    saved = await read();
    expect(saved!.slips.map((s) => s.tokenId), isNot(contains(today.id)));

    await t.runAsync(() => backend.signOut());
    expect(await read(), isNull);
  });

  testWidgets('P16 list, saved slip, Try again, and Home when internet returns', (t) async {
    final auth = _OfflineAuth();
    final shared = <String>[];
    await startApp(t, auth: auth, shared: shared, savedSlips: [
      _slip('t2', 'A-4', 1, 'Shazia Begum', 'Mother'),
      _slip('t1', 'A-19', 0, 'Ali Raza', 'Self', self: true),
      _slip('old', 'A-2', -1, 'Old Token', 'Self', self: true),
    ]);
    await shot(t, 'p16_list');
    expect(_location, '/offline');
    for (final text in ['No internet', 'Your saved tokens', 'A token may have changed since then.', 'A-19', 'A-4', 'Today', 'Tomorrow']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('Last updated Today, '), findsOneWidget);
    expect(find.text('Connect to see the live queue'), findsOneWidget, reason: "today's token only");
    expect(find.text('A-2'), findsNothing, reason: 'its day has passed');
    expect(t.getTopLeft(find.text('A-19')).dy, lessThan(t.getTopLeft(find.text('A-4')).dy), reason: 'soonest first');
    for (final forbidden in ['Now serving', 'Ahead of you', '● Live', 'Cancel token', 'Home', 'Account']) {
      expect(find.textContaining(forbidden), findsNothing, reason: forbidden);
    }

    await t.tap(find.text('Show slip').first);
    await settle(t);
    await shot(t, 'p16_slip');
    expect(_location, '/offline/slip/t1');
    expect(find.textContaining('Offline · last updated Today, '), findsOneWidget);
    expect(find.text('Save to gallery'), findsOneWidget);
    expect(find.textContaining('Live'), findsNothing);
    await t.tap(find.text('Share slip'));
    for (var i = 0; i < 30 && shared.isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    }
    expect(shared.single, 'asani-token-A-19.png true');

    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);
    expect(_location, '/offline');

    await t.tap(find.text('Try again'));
    await t.pump(const Duration(milliseconds: 200));
    await shot(t, 'p16_trying');
    expect(find.text('Trying…'), findsOneWidget);
    await t.tap(find.text('Trying…'));
    await settle(t);
    expect(auth.tries, 1, reason: 'a second press does nothing');
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Still no internet.'), findsOneWidget);

    auth.emit(AuthState(AuthStatus.signedIn,
        user: AppUser(uid: 'u1', phone: '+923001234567', email: 'ali@example.com', name: 'Ali Raza', consentAcceptedAt: DateTime(2026))));
    await settle(t);
    expect(_location, '/home');
  });

  for (final (name, size, slips) in [
    ('p16_one', const Size(390, 844), 1),
    ('p16_empty', const Size(390, 844), 0),
    ('p16_tiny_list', const Size(320, 568), 5),
    ('p16_tiny_empty', const Size(320, 568), 0),
  ]) {
    testWidgets('P16 fits: $name', (t) async {
      await startApp(t, auth: _OfflineAuth(), size: size, savedSlips: [
        for (var i = 0; i < slips; i++)
          _slip('t$i', 'A-${100 + i}', i, i == 0 ? 'Muhammad Abdullah Chaudhry' : 'Ali Raza', 'Daughter', self: i == 0),
      ]);
      await shot(t, name);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('No saved tokens'), slips == 0 ? findsOneWidget : findsNothing);
    });
  }

  test('"last updated" names the day', () {
    final now = DateTime(2026, 11, 30, 18);
    expect(updatedLabel(DateTime(2026, 11, 30, 16, 32), now: now), 'Today, 4:32 PM');
    expect(updatedLabel(DateTime(2026, 11, 29, 23, 5), now: now), 'Yesterday, 11:05 PM');
    expect(updatedLabel(DateTime(2026, 11, 27, 9), now: now), 'Fri, 27 Nov, 9:00 AM');
  });
}

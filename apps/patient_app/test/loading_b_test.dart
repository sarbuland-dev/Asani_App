import 'dart:async';
import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/data/location_service.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/data/repositories/repositories.dart';
import 'loading_kit.dart';

class SlowGps implements LocationService {
  SlowGps([this.at]);
  final GeoPoint? at;
  @override
  Future<LocationAccess> access() async => LocationAccess.granted;
  @override
  Future<LocationAccess> request() async => LocationAccess.granted;
  // The app's own limit (location_service.dart): GPS indoors answers nothing for 10 s.
  @override
  Future<GeoPoint?> current() => Future.delayed(const Duration(seconds: 10), () => at);
  @override
  Future<void> openSettings() async {}
}

void main() {
  setUpAll(fonts);

  testWidgets('doctor list does not wait for GPS', (t) async {
    await start(t, [locationServiceProvider.overrideWithValue(SlowGps())]);
    go('/search?tab=doctors&speciality=${Speciality.generalPhysician.name}');
    await settle(t, 5);
    var ms = 500;
    if (find.byType(LoadingArea).evaluate().isEmpty) debugPrint('NOTE: no loader at start');
    while (find.byType(LoadingArea).evaluate().isNotEmpty && ms < 15000) {
      await t.pump(const Duration(milliseconds: 100));
      ms += 100;
    }
    debugPrint('MEASURED doctor list loader: $ms ms; clinics loaded: ${container.read(clinicsProvider('Lahore')).hasValue}');
    await t.pump(const Duration(seconds: 11));
    expect(ms, lessThan(3000));
  });

  testWidgets('a tab that never gets an answer says so', (t) async {
    final never = StreamController<List<Token>>.broadcast();
    var loads = 0;
    await start(t, [myTokensProvider.overrideWith((ref) { loads++; return never.stream; })]);
    go('/tokens');
    const slow = 'This is taking longer than usual. Check your internet connection.';
    await settle(t, 100);
    final logo = t.getCenter(find.byType(AsaniLoader));
    expect(find.text(slow), findsNothing);
    await settle(t, 500);
    // Board P9: the logo stands still where the loader was, with the message and Retry under it.
    expect(find.text(slow), findsOneWidget);
    expect(t.widget<AsaniLoader>(find.byType(AsaniLoader)).running, isFalse);
    expect(t.getCenter(find.byType(AsaniLoader)), logo);
    expect(find.text('Go back'), findsNothing);
    final before = loads;
    await t.tap(find.text('Retry'));
    await settle(t, 5);
    expect(loads, before + 1, reason: 'asks again');
    expect(find.text(slow), findsNothing);
    expect(t.widget<AsaniLoader>(find.byType(AsaniLoader)).running, isTrue);
    await settle(t, 155);
    expect(find.text(slow), findsOneWidget, reason: 'the 15 seconds start over');
    never.add(const []);
    await settle(t, 5);
    expect(find.text(slow), findsNothing, reason: 'the data takes its place by itself');
    expect(find.byType(AsaniLoader), findsNothing);
  });

  testWidgets('a full page that never gets an answer has Retry and Go back', (t) async {
    await start(t, [clinicProvider.overrideWith((ref, id) => StreamController<Clinic?>().stream)]);
    go('/clinic/c_alshifa');
    await settle(t, 160);
    expect(find.textContaining('taking longer than usual'), findsOneWidget);
    expect(find.text('Retry').hitTestable(), findsOneWidget);
    await t.tap(find.text('Go back'));
    await settle(t);
    expect(find.byType(LoadingScreen), findsNothing);
    expect(find.textContaining('Good '), findsOneWidget, reason: 'Home, there was no page before');
  });

  testWidgets('on a small phone with large text Retry can be reached', (t) async {
    await start(t, [myTokensProvider.overrideWith((ref) => StreamController<List<Token>>().stream)]);
    t.view.physicalSize = const Size(320, 480) * 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    go('/tokens');
    await settle(t, 165);
    await t.drag(find.textContaining('taking longer than usual'), const Offset(0, -300));
    await settle(t, 5);
    expect(find.text('Retry').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('pull to refresh on Home reloads tokens too', (t) async {
    var tokenLoads = 0, clinicLoads = 0;
    await start(t, [
      myTokensProvider.overrideWith((ref) { tokenLoads++; return backend.watchMyTokens(); }),
      clinicsProvider.overrideWith((ref, c) { clinicLoads++; return backend.watchClinics(c); }),
    ]);
    final a = tokenLoads, b = clinicLoads;
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, 300));
    await settle(t, 4);
    await settle(t, 30);
    debugPrint('MEASURED refresh: clinics $b -> $clinicLoads, tokens $a -> $tokenLoads');
    expect(clinicLoads, greaterThan(b));
    expect(tokenLoads, greaterThan(a));
  });

  testWidgets('screens open while their data is still loading', (t) async {
    await start(t, [
      doctorsProvider.overrideWith((ref, id) => const Stream.empty()),
      notificationsProvider.overrideWith((ref) => StreamController<List<AppNotification>>().stream),
      queueDayProvider.overrideWith((ref, k) => StreamController<QueueDay>().stream),
    ]);
    go('/inbox'); await settle(t);
    go('/home'); await settle(t);
    go('/family'); await settle(t);
    go('/account'); await settle(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('distance and order come when the GPS answers', (t) async {
    await start(t, [locationServiceProvider.overrideWithValue(SlowGps(DemoLocationService.johar))]);
    go('/search?tab=doctors&speciality=${Speciality.generalPhysician.name}');
    await settle(t, 5);
    expect(find.textContaining(' km'), findsNothing);
    expect(find.textContaining('Turn on location'), findsNothing, reason: 'it is on, only slow');
    await settle(t, 110);
    expect(find.textContaining(' km'), findsWidgets);
  });

  testWidgets('"Load older tokens" says when it failed', (t) async {
    await start(t, [tokenRepositoryProvider.overrideWith((ref) => OldTokensFail(backend))]);
    await t.runAsync(() async {
      final p = (await backend.watchMyPatients().first).first;
      final k = await backend.bookToken(clinicId: 'c_alshifa', doctorId: 'd_ayesha', patientId: p.id, date: dayKey(pktNow().add(const Duration(days: 1))));
      await backend.cancelToken(k.id);
    });
    go('/tokens');
    await settle(t);
    await t.tap(find.textContaining('Past').first);
    await settle(t);
    await t.scrollUntilVisible(find.text('Load older tokens'), 200, scrollable: find.byType(Scrollable).hitTestable().last);
    await settle(t, 3);
    await t.tap(find.text('Load older tokens'));
    await settle(t, 5);
    expect(find.textContaining('Could not load older tokens'), findsOneWidget);
    expect(find.text('Load older tokens'), findsOneWidget, reason: 'can be tried again');
    await settle(t, 50);
  });
}

class OldTokensFail implements TokenRepository {
  OldTokensFail(this.real);
  final TokenRepository real;
  @override
  Stream<List<Token>> watchMyTokens() => real.watchMyTokens();
  @override
  Stream<Token?> watchToken(String id) => real.watchToken(id);
  @override
  Stream<QueueAlert> get alerts => real.alerts;
  @override
  Future<List<Token>> loadOlderTokens(DateTime before, {int limit = 50}) => Future.error(Exception('no internet'));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

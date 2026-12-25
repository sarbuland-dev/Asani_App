// A live-feed error after the data has loaded must not take the page away.
import 'dart:async';
import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/data/providers.dart';
import 'loading_kit.dart';

/// As in the app: Riverpod tries again by itself, and the value is "loading" meanwhile.
Duration? again(int count, Object error) => const Duration(minutes: 5);

void main() {
  setUpAll(fonts);
  final drop = Exception('RealtimeSubscribeException(status: channelError, details: null)');

  testWidgets('clinic page keeps its data when the live feed drops', (t) async {
    final c = StreamController<Clinic?>.broadcast();
    await start(t, [clinicProvider.overrideWith((ref, id) => c.stream)]);
    go('/clinic/c_alshifa');
    await settle(t, 3);
    c.add(await t.runAsync<Clinic?>(() => backend.watchClinic('c_alshifa').first));
    await settle(t);
    expect(find.text('Choose a doctor'), findsOneWidget);
    c.addError(drop);
    await settle(t);
    expect(find.text('Choose a doctor'), findsOneWidget, reason: 'data was already loaded');
  });

  testWidgets('home list keeps its clinics when the live feed drops', (t) async {
    final c = StreamController<List<Clinic>>.broadcast();
    await start(t, [clinicsProvider.overrideWith((ref, city) => c.stream)]);
    c.add((await t.runAsync(() => backend.watchClinics('Lahore').first))!);
    await settle(t);
    expect(find.text('Something went wrong', skipOffstage: false), findsNothing);
    c.addError(drop);
    await settle(t);
    expect(find.text('Something went wrong', skipOffstage: false), findsNothing, reason: 'data was already loaded');
  });

  testWidgets('tokens tab keeps its list when the live feed drops', (t) async {
    final c = StreamController<List<Token>>.broadcast();
    await start(t, [myTokensProvider.overrideWith((ref) => c.stream)]);
    c.add(const []);
    go('/tokens');
    await settle(t);
    expect(find.text('Something went wrong'), findsNothing);
    c.addError(drop);
    await settle(t);
    expect(find.text('Something went wrong'), findsNothing, reason: 'data was already loaded');
  });

  for (final (name, retry) in [('no retry', null), ('with the automatic retry', again)]) {
    testWidgets('My tokens and Home keep a booked token when the feed drops, $name', (t) async {
      final c = StreamController<List<Token>>.broadcast();
      addTearDown(c.close);
      await start(t, [myTokensProvider.overrideWith((ref) => c.stream)], retry);
      final list = (await t.runAsync(() async {
        final p = (await backend.watchMyPatients().first).first;
        final token = await backend.bookToken(
            clinicId: 'c_alshifa', doctorId: 'd_ayesha', patientId: p.id, date: dayKey(pktNow().add(const Duration(days: 1))));
        return [token];
      }))!;
      go('/tokens');
      c.add(list);
      await settle(t);
      final label = find.textContaining(list.first.label);
      expect(label, findsWidgets);
      c.addError(drop);
      await settle(t);
      expect(label, findsWidgets, reason: 'My tokens');
      expect(find.byType(LoadingArea), findsNothing);
      go('/home');
      await settle(t);
      expect(label, findsWidgets, reason: 'Home');
      await t.pumpWidget(const SizedBox());
      container.dispose();
    });
  }

  testWidgets('an error with nothing to show is the error page with Retry', (t) async {
    await start(t, [notificationsProvider.overrideWith((ref) => Stream.error(drop))]);
    go('/inbox');
    await settle(t);
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}

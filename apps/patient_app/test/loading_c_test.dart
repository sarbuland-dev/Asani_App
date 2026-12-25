// A tap that saves or deletes must show that it is working.
import 'dart:async';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/data/repositories/repositories.dart';
import 'loading_kit.dart';

class SlowPhotos implements PhotoRepository {
  int calls = 0;
  @override
  Future<void> removeAll() { calls++; return Completer<void>().future; }
  @override
  Future<void> remove(String patientId) { calls++; return Completer<void>().future; }
  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #watchStamps ? Stream.value(<String, DateTime>{}) : super.noSuchMethod(i);
}

void main() {
  setUpAll(fonts);
  testWidgets('delete account shows progress', (t) async {
    final photos = SlowPhotos();
    await start(t, [photoRepositoryProvider.overrideWithValue(photos)]);
    go('/account');
    await settle(t);
    Future<void> once() async {
      await t.scrollUntilVisible(find.text('Delete account'), 200, scrollable: find.byType(Scrollable).hitTestable().first);
      await t.ensureVisible(find.text('Delete account'));
      await settle(t, 5);
      await t.tap(find.text('Delete account'));
      await settle(t);
      await t.enterText(find.byType(TextField).last, 'DELETE');
      await settle(t, 3);
      await t.ensureVisible(find.text('Delete my account'));
      await settle(t, 3);
      await t.tap(find.text('Delete my account'));
      await settle(t, 30);
    }
    await once();
    final loaders = find.byType(AsaniLoader).evaluate().length + find.byType(BusyLabel).evaluate().length;
    debugPrint('MEASURED delete running: ${photos.calls} call(s), loaders on screen: $loaders');
    // Neither a second tap, Back nor a swipe down gets past it.
    await t.tap(find.text('Deleting…'));
    await t.binding.handlePopRoute();
    await t.drag(find.text('Delete your account?'), const Offset(0, 500));
    await settle(t);
    expect(find.text('Deleting…'), findsOneWidget);
    expect(photos.calls, 1);
    expect(loaders, greaterThan(0));
  });

  testWidgets('log out shows progress, says why it failed, and can be tried again', (t) async {
    final auth = StuckAuth();
    await start(t, [authRepositoryProvider.overrideWith((ref) => auth..real = backend)]);
    go('/account');
    await settle(t);
    await t.scrollUntilVisible(find.text('Log out'), 200, scrollable: find.byType(Scrollable).hitTestable().first);
    await settle(t, 3);
    await t.tap(find.text('Log out'));
    await settle(t);
    await t.tap(find.text('Log out').last);
    await settle(t, 5);
    expect(find.text('Logging out…'), findsOneWidget);
    await t.tap(find.text('Logging out…'));
    expect(auth.calls, 1);
    auth.work.completeError(Exception('no internet'));
    await settle(t, 5);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    auth.work = Completer();
    await t.tap(find.text('Log out').last);
    await settle(t, 5);
    expect(auth.calls, 2);
    auth.work.complete();
    await settle(t);
    expect(find.text('Log out?'), findsNothing);
  });

  testWidgets('notifications on/off shows progress and takes one tap', (t) async {
    final auth = StuckAuth();
    await start(t, [authRepositoryProvider.overrideWith((ref) => auth..real = backend)]);
    go('/account');
    await settle(t);
    await t.tap(find.text('Notifications'));
    await settle(t, 3);
    expect(find.text('Turning off…'), findsOneWidget);
    await t.tap(find.text('Notifications'));
    await settle(t, 3);
    expect(auth.calls, 1);
    auth.work.complete();
    await settle(t, 5);
    expect(find.text('Turning off…'), findsNothing);
    await settle(t, 50);
  });

  testWidgets('remove member shows progress', (t) async {
    final photos = SlowPhotos();
    await start(t, [photoRepositoryProvider.overrideWithValue(photos)]);
    final p = (await t.runAsync(() async => (await backend.watchMyPatients().first).firstWhere((p) => !p.isSelf)))!;
    go('/family/${p.id}/edit');
    await settle(t, 40);
    await t.ensureVisible(find.text('Remove profile'));
    await settle(t, 3);
    await t.tap(find.text('Remove profile'));
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(find.text('Removing…'), findsOneWidget);
    await t.tap(find.text('Removing…'));
    await settle(t);
    expect(photos.calls, 1);
  });
}

class StuckAuth implements AuthRepository {
  late AuthRepository real;
  Completer<void> work = Completer();
  int calls = 0;
  @override
  Stream<AuthState> watchAuth() => real.watchAuth();
  @override
  Future<void> signOut() { calls++; return work.future; }
  @override
  Future<void> setQueueAlerts(bool on) { calls++; return work.future; }
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

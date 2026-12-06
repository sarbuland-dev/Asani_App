// Profile photos (D-87, board P17): the fit screen, the Family album, Change photo, and the first sign-up step.
import 'dart:io';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:patient_app/app.dart';
import 'package:patient_app/core/router/app_router.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/photos/memory_photo_repository.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/features/photos/fit_photo_screen.dart';
import 'package:patient_app/features/photos/photo_tools.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A plain 800 × 600 JPEG, wide so that the fit screen has something to crop.
Uint8List sample({int width = 800, int height = 600}) {
  final photo = img.Image(width: width, height: height);
  img.fill(photo, color: img.ColorRgb8(30, 120, 100));
  return Uint8List.fromList(img.encodeJpg(photo, quality: 80));
}

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final text = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      text.addFont(Future.value(ByteData.sublistView(File('assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await text.load();
  });

  group('the numbers behind the fit screen', () {
    test('zoom 1 shows the largest square the picture allows, in the middle', () {
      final a = visibleArea(width: 800, height: 600, view: 286, zoom: 1, shift: Offset.zero);
      expect(a.width, closeTo(600, 0.01));
      expect(a.left, closeTo(100, 0.01));
      expect(a.top, closeTo(0, 0.01));
    });

    test('zooming in shows a smaller square; dragging moves it the other way', () {
      final zoomed = visibleArea(width: 800, height: 600, view: 286, zoom: 2, shift: Offset.zero);
      expect(zoomed.width, closeTo(300, 0.01));
      // Dragging the picture to the right shows more of its left side.
      final moved = visibleArea(width: 800, height: 600, view: 286, zoom: 2, shift: const Offset(40, 0));
      expect(moved.left, lessThan(zoomed.left));
    });

    test('a picked photo is shrunk and the framed square is saved small', () async {
      final prepared = await preparePicked(sample(width: 3200, height: 2400));
      expect(prepared.width, 1600);
      expect(prepared.height, 1200);
      final jpeg = await cropToJpeg(prepared.bytes, visibleArea(width: prepared.width, height: prepared.height, view: 286, zoom: 1, shift: Offset.zero));
      final out = img.decodeJpg(jpeg)!;
      expect(out.width, photoSide);
      expect(out.height, photoSide);
      expect(jpeg.lengthInBytes, lessThan(1024 * 1024), reason: 'the bucket allows 1 MB');
    });

    test('something that is not a picture is refused', () async {
      await expectLater(preparePicked(Uint8List.fromList([1, 2, 3, 4])), throwsA(isA<FormatException>()));
    });
  });

  test('the in-memory photo store tells who has a photo, and forgets removed ones', () async {
    final repo = MemoryPhotoRepository();
    final seen = <Set<String>>[];
    final sub = repo.watchStamps().listen((m) => seen.add(m.keys.toSet()));
    await Future<void>.delayed(Duration.zero);
    await repo.save('p1', sample());
    await repo.save('p2', sample());
    await repo.remove('p1');
    await Future<void>.delayed(Duration.zero);
    expect(seen.last, {'p2'});
    expect(await repo.load('p2', DateTime.now()), isNotNull);
    expect(await repo.load('p1', DateTime.now()), isNull);
    await repo.removeAll();
    await Future<void>.delayed(Duration.zero);
    expect(seen.last, isEmpty);
    await sub.cancel();
  });

  testWidgets('Fit your photo: Use photo gives a square JPEG, Retake asks for another picture', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final prepared = await t.runAsync(() => preparePicked(sample()));
    FitResult? result;
    Future<void> open() async {
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => result = await Navigator.of(context).push<FitResult>(
                    MaterialPageRoute(builder: (_) => FitPhotoScreen(photo: prepared!, name: 'Ali Raza'))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    await open();
    expect(find.text('Fit your photo'), findsOneWidget);
    expect(find.text('Pinch to zoom · drag to move'), findsOneWidget);
    expect(find.text('Ali Raza'), findsOneWidget);
    await t.drag(find.bySemanticsLabel(RegExp('Your photo')), const Offset(30, 10));
    await t.pump();
    await t.tap(find.text('Use photo'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pumpAndSettle();
    expect(result, isA<FitUse>());
    final jpeg = (result as FitUse).jpeg;
    final out = img.decodeJpg(jpeg)!;
    expect([out.width, out.height], [photoSide, photoSide]);

    result = null;
    await open();
    await t.tap(find.text('Retake'));
    await t.pumpAndSettle();
    expect(result, isA<FitRetake>());
  });

  testWidgets('Fit your photo: zoom slider and buttons, turn left and right, and Reset', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final prepared = await t.runAsync(() => preparePicked(sample()));
    FitResult? result;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => result = await Navigator.of(context).push<FitResult>(
                  MaterialPageRoute(builder: (_) => FitPhotoScreen(photo: prepared!, name: 'Ali Raza'))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    double zoom() => t.widget<Slider>(find.byType(Slider)).value;

    expect(zoom(), 1);
    await t.tap(find.byTooltip('Zoom in'));
    await t.tap(find.byTooltip('Zoom in'));
    await t.pump();
    expect(zoom(), 2, reason: 'each tap on + is half a step');
    await t.tap(find.byTooltip('Zoom out'));
    await t.pump();
    expect(zoom(), 1.5);
    await t.drag(find.byType(Slider), const Offset(300, 0));
    await t.pump();
    expect(zoom(), greaterThan(3));

    // Turning starts the framing again from the middle.
    await t.tap(find.text('Turn right'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump();
    expect(zoom(), 1);
    await t.tap(find.text('Turn left'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump();
    await t.tap(find.byTooltip('Zoom in'));
    await t.pump();
    expect(zoom(), 1.5);
    await t.tap(find.text('Reset'));
    await t.pump();
    expect(zoom(), 1);

    await t.tap(find.text('Turn right'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump();
    await t.tap(find.text('Use photo'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pumpAndSettle();
    final out = img.decodeJpg((result as FitUse).jpeg)!;
    expect([out.width, out.height], [photoSide, photoSide], reason: 'a turned picture still gives a square photo');
  });

  test('a picture can be turned a quarter, and a quarter back', () async {
    final prepared = await preparePicked(sample());
    final right = await turnQuarter(prepared, clockwise: true);
    expect([right.width, right.height], [600, 800]);
    final back = await turnQuarter(right, clockwise: false);
    expect([back.width, back.height], [800, 600]);
  });

  group('in the app', () {
    late DemoBackend backend;
    late ProviderContainer container;

    Future<void> start(WidgetTester t, {bool signedIn = true}) async {
      t.view.physicalSize = const Size(390, 844) * 2;
      t.view.devicePixelRatio = 2;
      t.view.padding = const FakeViewPadding(top: 88);
      t.view.viewPadding = const FakeViewPadding(top: 88);
      addTearDown(t.view.reset);
      await t.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        backend = await DemoBackend.create();
        await backend.update(backend.settings.copyWith(autoAdvanceQueue: false, introSeen: true, primerShown: true, notificationsAllowed: true));
        if (signedIn) {
          await backend.sendEmailOtp('demo@asani.pk');
          await backend.verifyEmailOtp('demo@asani.pk', DemoBackend.demoOtp);
          await backend.createProfile(name: 'Ali Raza', age: 34, gender: Gender.male, phone: '3001234567');
          await backend.addPatient(name: 'Shazia Begum', age: 61, gender: Gender.female, relation: Relation.mother);
        }
      });
      container = ProviderContainer(retry: (_, _) => null, overrides: [backendProvider.overrideWithValue(backend)]);
      addTearDown(() {
        container.dispose();
        backend.dispose();
      });
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const AsaniApp()));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('the Family tab is an album: a polaroid and a row for each person, and a photo replaces the initials', (t) async {
      await start(t);
      container.read(routerProvider).go('/family');
      await settle(t);
      expect(find.textContaining('Your family album'), findsOneWidget);
      expect(find.text('Ali · You'), findsOneWidget);
      expect(find.text('Shazia'), findsWidgets);
      expect(find.text('Shazia Begum'), findsWidgets);
      expect(find.byType(Image), findsNothing, reason: 'nobody has a photo yet');

      final mother = (await t.runAsync(() => backend.watchMyPatients().first))!.firstWhere((p) => !p.isSelf);
      await t.runAsync(() => container.read(photoRepositoryProvider).save(mother.id, sample()));
      await settle(t);
      expect(find.byType(Image), findsWidgets, reason: 'her photo is in the album and in her row');
    });

    testWidgets('P17b swiping the front polaroid brings the next person forward', (t) async {
      await start(t);
      container.read(routerProvider).go('/family');
      await settle(t);
      expect(find.text('Ali Raza · 1 of 4'), findsOneWidget);
      await t.drag(find.text('Ali · You'), const Offset(-200, 0));
      await settle(t);
      expect(find.textContaining('· 2 of 4'), findsOneWidget);
      expect(find.text('Ali Raza · 1 of 4'), findsNothing);
      await t.drag(find.byType(Stack).first, const Offset(200, 0), warnIfMissed: false);
      await settle(t);
    });

    testWidgets('a person page has the photo header, the stat cards and Change photo', (t) async {
      await start(t);
      final mother = (await t.runAsync(() => backend.watchMyPatients().first))!.firstWhere((p) => !p.isSelf);
      container.read(routerProvider).go('/family/${mother.id}');
      await settle(t);
      expect(find.text('Mother'), findsOneWidget);
      expect(find.text('Shazia Begum'), findsOneWidget);
      expect(find.text('Add photo'), findsOneWidget, reason: 'no photo yet');
      expect(find.text('Edit details'), findsOneWidget, reason: 'one way to edit, not two');
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.text('Clinics'), findsOneWidget);
      expect(find.text('Last visit'), findsOneWidget);

      // Change photo: Camera and Gallery, but no Remove while there is no photo.
      await t.tap(find.text('Add photo'));
      await settle(t);
      expect(find.text("Change Shazia's photo"), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
      expect(find.text("Photos stay in your family's app"), findsOneWidget);
    });

    testWidgets('Remove takes the photo away', (t) async {
      await start(t);
      final mother = (await t.runAsync(() => backend.watchMyPatients().first))!.firstWhere((p) => !p.isSelf);
      await t.runAsync(() => container.read(photoRepositoryProvider).save(mother.id, sample()));
      container.read(routerProvider).go('/family/${mother.id}');
      await settle(t);
      expect(find.text('Change photo'), findsOneWidget);
      await t.tap(find.text('Change photo'));
      await settle(t);
      expect(find.text('Remove'), findsOneWidget);
      await t.tap(find.text('Remove'));
      await settle(t);
      expect(find.text('Photo removed.'), findsOneWidget);
      expect(container.read(photoStampsProvider).value, isEmpty);
    });

    testWidgets('the doctor page buttons use short words and never get cut off, also with very large text', (t) async {
      await start(t);
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      container.read(routerProvider).go('/doctor/c_alshifa/d_ayesha');
      await settle(t);
      expect(find.text('Other day'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Book (today|[A-Z][a-z]{2})$|^Pick a day$')), findsOneWidget);
      expect(find.textContaining('Another'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('first sign-up starts with the photo step; Skip for now goes on to step 2', (t) async {
      await start(t, signedIn: false);
      await t.runAsync(() async {
        await backend.sendEmailOtp('new@asani.pk');
        await backend.verifyEmailOtp('new@asani.pk', DemoBackend.demoOtp);
      });
      await settle(t);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      expect(find.text('Put a face to\nyour profile'), findsOneWidget);
      expect(find.text('Camera'), findsWidgets);
      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text("Photos stay in your family's app"), findsOneWidget);
      await t.tap(find.text('Skip for now'));
      await settle(t);
      expect(find.textContaining('Step 2 of 2'), findsOneWidget);
      expect(find.text('Your profile'), findsOneWidget);
    });
  });
}

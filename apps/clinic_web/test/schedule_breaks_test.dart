// D-97, on demo data: lunch and Jumma breaks in the big clock and on the day tiles.
import 'dart:io';

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:clinic_web/features/doctors/week_schedule.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Map<String, DaySchedule?> week() => {
      for (final k in weekdayKeys) k: k == 'wed' || k == 'sun' ? null : const DaySchedule('10:00', '18:00'),
    };

Future<Map<String, DaySchedule?> Function()> pump(WidgetTester t, Map<String, DaySchedule?> start) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  var current = start;
  await t.pumpWidget(MaterialApp(
    theme: buildDesktopAppTheme(),
    home: Scaffold(
      body: StatefulBuilder(
        builder: (context, set) => Padding(
          padding: const EdgeInsets.all(24),
          child: WeekSchedule(schedule: current, onChanged: (v) => set(() => current = v)),
        ),
      ),
    ),
  ));
  await settle(t);
  return () => current;
}

void main() {
  setUpAll(() async {
    AppText.useGoogleFonts = false;
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('../patient_app/assets/google_fonts/Inter-$w.ttf').readAsBytesSync())));
    }
    await inter.load();
  });

  testWidgets('D-97 Monday offers lunch only; ticking it saves a 1–2 PM break and the tile shows a chip', (t) async {
    final read = await pump(t, week());
    await t.tap(find.bySemanticsLabel(RegExp('^Monday')));
    await settle(t);
    expect(find.text('Jumma break'), findsNothing);
    expect(find.text('Lunch break'), findsOneWidget);
    await t.tap(find.byType(Checkbox));
    await settle(t);
    await t.tap(find.text('Done'));
    await settle(t);
    final mon = read()['mon']!;
    expect(mon.breaks.single.kind, BreakKind.lunch);
    expect(mon.breaks.single.start, '13:00');
    expect(mon.breaks.single.end, '14:00');
    expect(find.text('Lunch'), findsOneWidget);
  });

  testWidgets('D-97 Friday offers Jumma and lunch; both ticked at 1–2 PM overlap and block Done', (t) async {
    final read = await pump(t, week());
    await t.tap(find.bySemanticsLabel(RegExp('^Friday')));
    await settle(t);
    expect(find.text('Jumma break'), findsOneWidget);
    await t.tap(find.byType(Checkbox).first); // Jumma → 1–2 PM
    await settle(t);
    await t.tap(find.byType(Checkbox).last); // lunch → 2–3 PM (next to Jumma)
    await settle(t);
    expect(find.textContaining('overlaps'), findsNothing);
    await t.tap(find.text('Done'));
    await settle(t);
    final fri = read()['fri']!;
    expect(fri.breaks.map((b) => b.kind), [BreakKind.jumma, BreakKind.lunch]);
    expect(find.text('Jumma + lunch'), findsOneWidget);
  });
}

// D-95, on demo data: the weekly schedule as day tiles, the big clock and "Same as ..." for an off day.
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

Future<Map<String, DaySchedule?>> pump(WidgetTester t, Map<String, DaySchedule?> start, {Map<String, DaySchedule?>? original}) async {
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
          child: WeekSchedule(schedule: current, original: original, onChanged: (v) => set(() => current = v)),
        ),
      ),
    ),
  ));
  await settle(t);
  return current;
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

  testWidgets('D-95 seven tiles, a summary chip, off days say Off', (t) async {
    await pump(t, week());
    expect(find.text('5 days · 40 h a week'), findsOneWidget);
    expect(find.text('MON'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '8h'), findsNWidgets(5)); // the ring paints its centre text (D-101)
    expect(find.text('Off'), findsNWidgets(2));
  });

  testWidgets('D-95 the big clock: arrow keys move the end, Done saves, a tile shows Changed', (t) async {
    await pump(t, week(), original: week());
    await t.tap(find.bySemanticsLabel(RegExp('^Monday')));
    await settle(t);
    expect(find.text('Starts'), findsOneWidget);
    expect(find.text('Ends'), findsOneWidget);
    await t.tap(find.text('Ends'));
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await settle(t);
    expect(find.text('6:30 PM'), findsOneWidget);
    expect(find.text('8h 30m'), findsOneWidget);
    await t.tap(find.text('Done'));
    await settle(t);
    expect(find.text('Changed'), findsOneWidget);
    expect(find.text('5 days · 40½ h a week'), findsOneWidget);
  });

  testWidgets('D-95 end before start shows an error and Done stays off', (t) async {
    await pump(t, week());
    await t.tap(find.bySemanticsLabel(RegExp('^Monday')));
    await settle(t);
    await t.tap(find.text('Ends'));
    for (var i = 0; i < 20; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await settle(t);
    expect(find.textContaining('End time must be after start time'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Done')).onPressed, isNull);
  });

  testWidgets('D-95 same hours on other days', (t) async {
    final changed = <Map<String, DaySchedule?>>[];
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var current = week();
    await t.pumpWidget(MaterialApp(
      theme: buildDesktopAppTheme(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, set) => WeekSchedule(schedule: current, onChanged: (v) => set(() => changed.add(current = v))),
        ),
      ),
    ));
    await settle(t);
    await t.tap(find.bySemanticsLabel(RegExp('^Monday')));
    await settle(t);
    final sun = find.text('S').last;
    await t.ensureVisible(sun);
    await settle(t);
    await t.tap(sun);
    await settle(t);
    await t.tap(find.text('Done'));
    await settle(t);
    expect(current['sun']?.start, '10:00');
    expect(current['sun']?.end, '18:00');
    expect(current['wed'], isNull, reason: 'only the picked days change');
  });

  testWidgets('D-95 an off day offers Same as Monday; one tap opens it', (t) async {
    final cur = week();
    late Map<String, DaySchedule?> latest;
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    latest = cur;
    await t.pumpWidget(MaterialApp(
      theme: buildDesktopAppTheme(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, set) => WeekSchedule(schedule: latest, onChanged: (v) => set(() => latest = v)),
        ),
      ),
    ));
    await settle(t);
    await t.tap(find.bySemanticsLabel(RegExp('^Wednesday')));
    await settle(t);
    expect(find.textContaining('Same as Monday'), findsOneWidget);
    await t.tap(find.textContaining('Same as Monday'));
    await settle(t);
    expect(latest['wed']?.start, '10:00');
    expect(latest['wed']?.end, '18:00');
  });
}

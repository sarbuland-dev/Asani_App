import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/core/widgets/line_rows.dart';
import 'package:patient_app/features/family/person_fields.dart';

void main() {
  setUpAll(() => AppText.useGoogleFonts = false);

  testWidgets('the agreement circle on the line ticks it, 48 x 48', (t) async {
    t.view.physicalSize = const Size(375, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final draft = PersonDraft.me();
    await t.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: Scaffold(body: SingleChildScrollView(child: PersonFields(draft: draft))),
    ));
    await t.pump(const Duration(seconds: 3));
    final row = t.getCenter(find.textContaining('I agree to the'));
    for (final (dx, dy) in [(0.0, 0.0), (-23.0, 0.0), (23.0, 0.0), (0.0, -23.0), (0.0, 23.0)]) {
      final before = draft.agreed;
      await t.tapAt(Offset(LineRows.x + dx, row.dy + dy));
      await t.pump(const Duration(milliseconds: 400));
      expect(draft.agreed, !before, reason: 'tap at $dx, $dy');
    }
    // Only this circle is a control: the others just show the progress.
    final before = draft.agreed;
    await t.tapAt(Offset(LineRows.x, t.getCenter(find.text('Full name')).dy));
    await t.pump();
    expect(draft.agreed, before);
    draft.dispose();
  });
}

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/core/widgets/age_picker.dart';

void main() {
  setUpAll(() => AppText.useGoogleFonts = false);

  final ruler = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_RulerPainter');

  Future<TextEditingController> open(WidgetTester t, {String text = ''}) async {
    final age = TextEditingController(text: text);
    addTearDown(age.dispose);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 340, child: AgePicker(controller: age, onChanged: () {})))),
    ));
    return age;
  }

  test('only 0 to 120 is an age', () {
    expect(parseAge('0'), 0);
    expect(parseAge('120'), 120);
    expect(parseAge('121'), isNull);
    expect(parseAge('-1'), isNull);
    expect(parseAge(''), isNull);
  });

  testWidgets('sliding left adds years and stops at 120', (t) async {
    final age = await open(t, text: '34');
    await t.drag(ruler, const Offset(-130, 0));
    await t.pump();
    expect(int.parse(age.text), greaterThan(34));
    await t.drag(ruler, const Offset(-3000, 0));
    await t.pump();
    expect(age.text, '120');
  });

  testWidgets('sliding right stops at 0', (t) async {
    final age = await open(t, text: '6');
    await t.drag(ruler, const Offset(3000, 0));
    await t.pump();
    expect(age.text, '0');
  });

  testWidgets('a typed age over 120 is refused with a message', (t) async {
    await open(t);
    await t.enterText(find.byType(TextField), '121');
    await t.pump();
    expect(find.text('Age must be 0 to 120.'), findsOneWidget);
    await t.enterText(find.byType(TextField), '120');
    await t.pump();
    expect(find.text('Age must be 0 to 120.'), findsNothing);
  });

  testWidgets('tapping the number box starts typing', (t) async {
    await open(t, text: '34');
    await t.tap(find.text('years'), warnIfMissed: false);
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
  });
}

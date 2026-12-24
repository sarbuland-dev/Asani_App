import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/core/widgets/age.dart';

void main() {
  test('only 0 to 120 is an age', () {
    expect(parseAge('0'), 0);
    expect(parseAge('120'), 120);
    expect(parseAge('121'), isNull);
    expect(parseAge('-1'), isNull);
    expect(parseAge(''), isNull);
  });
}

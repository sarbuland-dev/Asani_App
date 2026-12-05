// D-92: clinic opening hours on the clinic page.
import 'package:asani_core/asani_core.dart';
import 'package:test/test.dart';

Clinic clinic(Map<String, DaySchedule?> hours) =>
    Clinic(id: 'c', name: 'C', area: 'A', city: 'Lahore', address: 'x', phone: '0', hours: hours);

void main() {
  test('no hours set: nothing to show', () {
    expect(clinic(const {}).hasHours, isFalse);
    expect(clinic(const {}).hoursLines, isEmpty);
    expect(clinic({for (final k in weekdayKeys) k: null}).hasHours, isFalse);
  });

  test('Monday to Saturday the same, Sunday closed', () {
    const nine = DaySchedule('09:00', '21:00');
    final c = clinic({for (final k in ['mon', 'tue', 'wed', 'thu', 'fri', 'sat']) k: nine, 'sun': null});
    expect(c.hoursLines, ['Mon–Sat · 9:00 AM – 9:00 PM', 'Sun · Closed']);
  });

  test('different days stay separate; a missing day means closed', () {
    final c = clinic({
      'mon': const DaySchedule('09:00', '13:00'),
      'tue': const DaySchedule('09:00', '13:00'),
      'wed': const DaySchedule('17:00', '21:00'),
    });
    expect(c.hoursLines, ['Mon–Tue · 9–1 PM'.replaceAll('9–1 PM', '9:00 AM – 1:00 PM'), 'Wed · 5–9 PM', 'Thu–Sun · Closed']);
  });

  test('hours survive toMap / fromMap', () {
    final c = clinic({'mon': const DaySchedule('09:00', '21:00'), 'sun': null});
    final back = Clinic.fromMap(c.toMap());
    expect(back.hours['mon']?.end, '21:00');
    expect(back.hours['sun'], isNull);
    expect(Clinic.fromMap({...c.toMap()}..remove('hours')).hasHours, isFalse, reason: 'old rows have no hours');
  });
}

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

  test('breaks (D-97) survive a round trip and compare equal', () {
    const day = DaySchedule('10:00', '21:00', [DayBreak(BreakKind.jumma, '13:00', '14:00'), DayBreak(BreakKind.lunch, '14:00', '15:00')]);
    final back = DaySchedule.fromMap(day.toMap())!;
    expect(back, day);
    expect(back.breakAt(13 * 60 + 10)?.kind, BreakKind.jumma);
    expect(back.breakAt(14 * 60)?.kind, BreakKind.lunch, reason: 'touching breaks: the later one starts at 14:00');
    expect(back.breakAt(15 * 60), isNull);
    expect(DaySchedule.fromMap({'start': '10:00', 'end': '18:00'})!.breaks, isEmpty, reason: 'old rows have no breaks');
    expect(const DaySchedule('10:00', '18:00').toMap().containsKey('breaks'), isFalse);
  });

  test('D-97 estimated wait skips breaks', () {
    const lunch = [DayBreak(BreakKind.lunch, '13:00', '14:00')];
    expect(estimatedWaitWithBreaks(3, 10, 11 * 60, lunch), 30, reason: 'done before lunch');
    expect(estimatedWaitWithBreaks(3, 10, 12 * 60 + 40, lunch), 90, reason: 'lunch lands inside: +60');
    expect(estimatedWaitWithBreaks(2, 10, 13 * 60 + 20, lunch), 60 + 20 - 20, reason: 'in lunch now: starts at 14:00');
    expect(estimatedWaitWithBreaks(2, 10, 14 * 60 + 5, lunch), 20, reason: 'after lunch');
    expect(estimatedWaitWithBreaks(2, 10, 11 * 60, const []), 20);
  });

  test('D-97 clinic page lines mention breaks', () {
    final c = clinic({'mon': const DaySchedule('09:00', '21:00', [DayBreak(BreakKind.lunch, '13:00', '14:00')]), 'tue': null});
    expect(c.hoursLines.first, 'Mon · 9:00 AM – 9:00 PM · Lunch 1–2 PM');
  });
}

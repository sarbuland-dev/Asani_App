// Editing a mobile number anywhere in the field, one key at a time as a phone
// keyboard does it. "|" marks the cursor.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/features/auth/phone_field.dart';

TextEditingValue v(String marked) =>
    TextEditingValue(text: marked.replaceAll('|', ''), selection: TextSelection.collapsed(offset: marked.indexOf('|')));

String show(TextEditingValue value) {
  final at = value.selection.extentOffset;
  return '${value.text.substring(0, at)}|${value.text.substring(at)}';
}

TextEditingValue format(TextEditingValue old, TextEditingValue next) => PkPhoneFormatter().formatEditUpdate(old, next);

TextEditingValue type(TextEditingValue old, String key) {
  final s = old.selection;
  return format(
      old,
      TextEditingValue(
          text: old.text.replaceRange(s.start, s.end, key), selection: TextSelection.collapsed(offset: s.start + key.length)));
}

TextEditingValue backspace(TextEditingValue old) {
  final s = old.selection;
  final from = s.isCollapsed ? s.start - 1 : s.start;
  return format(old, TextEditingValue(text: old.text.replaceRange(from, s.end, ''), selection: TextSelection.collapsed(offset: from)));
}

void main() {
  test('typing from empty adds the space and keeps the cursor at the end', () {
    var value = v('|');
    for (final key in '3001234567'.split('')) {
      value = type(value, key);
    }
    expect(show(value), '300 1234567|');
  });

  test('deleting and retyping in the middle keeps the cursor there', () {
    var value = v('300 123|4567');
    value = backspace(value);
    expect(show(value), '300 12|4567');
    value = backspace(value);
    expect(show(value), '300 1|4567');
    value = type(value, '8');
    expect(show(value), '300 18|4567');
    value = type(value, '9');
    expect(show(value), '300 189|4567');
  });

  test('editing before the space keeps the cursor there', () {
    var value = v('30|0 1234567');
    value = backspace(value);
    expect(show(value), '3|01 234567');
    value = type(value, '2');
    expect(show(value), '32|0 1234567');
  });

  test('backspace over the space moves past it, then deletes the digit', () {
    var value = backspace(v('300 |1234567'));
    expect(show(value), '300| 1234567');
    value = backspace(value);
    expect(show(value), '30|1 234567');
  });

  test('a full number takes no extra digit, so none is pushed off the end', () {
    expect(show(type(v('300 12|34567'), '9')), '300 12|34567');
    expect(show(type(v('|300 1234567'), '0')), '|300 1234567');
  });

  test('replacing a selected digit works on a full number', () {
    const old = TextEditingValue(text: '300 1234567', selection: TextSelection(baseOffset: 5, extentOffset: 6));
    expect(show(type(old, '9')), '300 19|34567');
  });

  test('a pasted or autofilled number with 0 or +92 is cleaned', () {
    expect(show(format(v('|'), v('+92 300 1234567|'))), '300 1234567|');
    expect(show(format(v('|'), v('03001234567|'))), '300 1234567|');
    expect(show(format(v('300 1111111|'), v('03217654321|'))), '321 7654321|');
  });

  test('a 0 typed first is dropped and the cursor stays at the start', () {
    expect(show(type(v('|'), '0')), '|');
    expect(show(type(v('|300 12'), '0')), '|300 12');
  });
}

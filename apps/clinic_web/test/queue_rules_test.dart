// Basic queue rules of the clinic web, on the demo data. The real server rules
// are tested in supabase/tests/database/.
import 'package:asani_core/asani_core.dart';
import 'package:clinic_web/core/errors/app_exception.dart';
import 'package:clinic_web/data/clinic_repository.dart';
import 'package:clinic_web/data/demo_clinic_repository.dart';
import 'package:clinic_web/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _clinic = 'c_alshifa';
const _doctor = 'd_ayesha';

void main() {
  late DemoClinicRepository repo;
  final today = dayKey(pktNow());

  setUp(() async {
    repo = DemoClinicRepository(simulate: false);
    await repo.signIn('clinic@alshifa.pk', DemoClinicRepository.demoPassword);
    await repo.session(_clinic, _doctor, SessionAction.start);
  });
  tearDown(() => repo.dispose());

  List<QueueToken> queue() => repo.tokens(_clinic, today).where((t) => t.token.doctorId == _doctor).toList();
  QueueToken fresh(String id) => repo.tokenById(id)!;

  Future<QueueToken> walkIn(String name) => repo.createWalkIn(_clinic, _doctor,
      newPatient: NewPatient(phone: '+923001112223', name: name, age: 30, gender: Gender.female));

  test('a wrong password does not sign in', () async {
    await repo.signOut();
    await expectLater(repo.signIn('clinic@alshifa.pk', 'wrong-password'), throwsA(isA<AppException>()));
    expect(repo.currentUser, isNull);
  });

  test('walk-ins get the next numbers and are already arrived', () async {
    final before = repo.queueDay(_clinic, _doctor, today).lastTokenNumber;
    final first = await walkIn('Sana Ali');
    final second = await walkIn('Hina Khan');
    expect(first.number, before + 1);
    expect(second.number, before + 2);
    expect(first.status, TokenStatus.arrived);
    expect(first.source, TokenSource.walkIn);
    expect(queue().map((t) => t.number).toSet().length, queue().length, reason: 'no number is used twice');
  });

  test('Next stops at a patient who has not arrived and changes nothing (D-24)', () async {
    NotArrived? stop;
    // Move on until the queue reaches someone who only booked.
    for (var i = 0; i < 60 && stop == null; i++) {
      final before = {for (final t in queue()) t.id: t.status};
      try {
        await repo.next(_clinic, _doctor);
      } on NotArrived catch (e) {
        stop = e;
        expect({for (final t in queue()) t.id: t.status}, before);
      }
    }
    expect(stop, isNotNull);

    final called = await repo.next(_clinic, _doctor, callNotArrived: stop!.tokenId);
    expect(called!.label, stop.label);
    expect(fresh(stop.tokenId).status, TokenStatus.called);
  });

  test('only one patient is called per doctor; the one before is completed', () async {
    final a = await walkIn('Sana Ali');
    final b = await walkIn('Hina Khan');
    await repo.tokenAction(a.id, TokenAction.callNow);
    await repo.tokenAction(b.id, TokenAction.callNow);
    expect(queue().where((t) => t.status == TokenStatus.called).map((t) => t.id), [b.id]);
    expect(fresh(a.id).status, TokenStatus.completed);
    await expectLater(repo.tokenAction(a.id, TokenAction.skip), throwsA(isA<AppException>().having((e) => e.code, 'code', 'completed')));
  });

  test('a skipped patient who comes back is called next', () async {
    final late = await walkIn('Sana Ali');
    await walkIn('Hina Khan');
    await repo.tokenAction(late.id, TokenAction.skip);
    expect(fresh(late.id).status, TokenStatus.skipped);
    await repo.tokenAction(late.id, TokenAction.arrive);
    final called = await repo.next(_clinic, _doctor);
    expect(called!.label, late.label);
  });

  test('Undo puts the queue back after Next', () async {
    final a = await walkIn('Sana Ali');
    await repo.tokenAction(a.id, TokenAction.skip);
    await repo.tokenAction(a.id, TokenAction.arrive);
    final before = {for (final t in queue()) t.id: t.status};
    await repo.next(_clinic, _doctor);
    expect(repo.canUndoNext(_doctor), isTrue);
    await repo.undoNext(_doctor);
    expect({for (final t in queue()) t.id: t.status}, before);
  });

  test('Next is refused while the session is paused', () async {
    await repo.session(_clinic, _doctor, SessionAction.pause);
    await expectLater(repo.next(_clinic, _doctor), throwsA(isA<AppException>().having((e) => e.code, 'code', 'paused')));
  });

  test('ending the session leaves nobody called and nobody only booked', () async {
    final a = await walkIn('Sana Ali');
    await repo.tokenAction(a.id, TokenAction.callNow);
    await repo.session(_clinic, _doctor, SessionAction.end);
    expect(queue().where((t) => t.status == TokenStatus.called || t.status == TokenStatus.booked), isEmpty);
    expect(fresh(a.id).status, TokenStatus.completed);
    await expectLater(walkIn('Too Late'), throwsA(isA<AppException>().having((e) => e.code, 'code', 'ended')));
  });

  test('D-92 Reopen session: End is undone, and only the patients End marked No-show come back', () async {
    final booked = queue().where((t) => t.status == TokenStatus.booked).map((t) => t.id).toList();
    expect(booked, isNotEmpty, reason: 'the demo queue has booked patients');
    final byHand = booked.first;
    await repo.tokenAction(byHand, TokenAction.noShow);
    await repo.session(_clinic, _doctor, SessionAction.end);
    expect(repo.queueDay(_clinic, _doctor, today).sessionStatus, SessionStatus.ended);

    await repo.session(_clinic, _doctor, SessionAction.reopen);
    expect(repo.queueDay(_clinic, _doctor, today).sessionStatus, SessionStatus.running);
    expect(fresh(byHand).status, TokenStatus.noShow, reason: 'marked No-show by hand stays so');
    for (final id in booked.skip(1)) {
      expect(fresh(id).status, TokenStatus.booked);
    }
    await expectLater(repo.session(_clinic, _doctor, SessionAction.reopen), throwsA(isA<AppException>()));
  });

  test("check-in finds today's token by its code", () async {
    final a = await walkIn('Sana Ali');
    expect(repo.findByCode(_clinic, a.label).token?.id, a.id);
    expect(repo.findByCode(_clinic, a.label.toLowerCase()).token?.id, a.id);
    expect(repo.findByCode(_clinic, 'Z-99').token, isNull);
    expect(repo.findByCode('c_dha', a.label).token?.id, isNot(a.id), reason: 'another clinic never gets it');
  });
}

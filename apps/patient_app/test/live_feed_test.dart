import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/data/supabase/live_feed.dart';

/// The live data rules of the Supabase layer (QA 2026-12-25, B-2 / B-3 / U-1): read first, catch up when the feed is
/// really live, keep the last data and reconnect with a growing delay, one channel for many listeners.
class _Conn implements LiveConnection {
  _Conn(this.onChange, this.onLive, this.onFail);
  final void Function() onChange;
  final void Function() onLive;
  final void Function(Object) onFail;
  bool closed = false;

  @override
  Future<void> close() async => closed = true;
}

class _Rig {
  _Rig({this.refreshEvery}) {
    feed = LiveFeed<int>(
      read: _read,
      refreshEvery: refreshEvery,
      backoff: backoff,
      open: ({required onChange, required onLive, required onFail}) {
        log.add('open');
        openTimes.add(DateTime.now());
        final c = _Conn(onChange, onLive, onFail);
        conns.add(c);
        return c;
      },
    );
  }

  final Duration? refreshEvery;
  final backoff = const [Duration(milliseconds: 20), Duration(milliseconds: 40), Duration(milliseconds: 80)];
  late final LiveFeed<int> feed;
  final log = <String>[];
  final conns = <_Conn>[];
  final openTimes = <DateTime>[];
  int value = 1;
  int reads = 0;
  Object? readError;
  Duration readDelay = Duration.zero;

  Future<int> _read() async {
    reads++;
    log.add('read');
    if (readDelay > Duration.zero) await Future<void>.delayed(readDelay);
    final e = readError;
    if (e != null) throw e;
    return value;
  }

  _Conn get conn => conns.last;
}

Future<void> _tick([int ms = 10]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('reads the one row first and opens the channel only after that', () async {
    final rig = _Rig();
    final got = <int>[];
    final sub = rig.feed.stream.listen(got.add);
    await _tick();
    expect(got, [1]);
    expect(rig.log, ['read', 'open']);
    await sub.cancel();
  });

  test('catches up when the channel goes live: a change between the read and "live" is not lost', () async {
    final rig = _Rig();
    final got = <int>[];
    final sub = rig.feed.stream.listen(got.add);
    await _tick();
    rig.value = 2; // changed after the first read, before the feed was live: no event reaches the app
    rig.conn.onLive();
    await _tick();
    expect(got, [1, 2]);
    await sub.cancel();
  });

  test('every change re-reads; changes that arrive during a read fold into one more read', () async {
    final rig = _Rig();
    final got = <int>[];
    final sub = rig.feed.stream.listen(got.add);
    await _tick();
    rig.conn.onLive();
    await _tick();
    final before = rig.reads;
    rig.readDelay = const Duration(milliseconds: 30);
    rig.value = 5;
    rig.conn.onChange();
    rig.conn.onChange();
    rig.conn.onChange();
    await _tick(150);
    expect(rig.reads - before, 2, reason: 'one read plus one more for the changes that came during it');
    expect(got.last, 5);
    await sub.cancel();
  });

  test('an open live token is re-read on a timer as a safety net', () async {
    final rig = _Rig(refreshEvery: const Duration(milliseconds: 40));
    final got = <int>[];
    final sub = rig.feed.stream.listen(got.add);
    await _tick();
    rig.conn.onLive();
    await _tick();
    rig.value = 7; // no event at all
    await _tick(120);
    expect(got.last, 7);
    await sub.cancel();
  });

  test('a failed channel keeps the last data, sends no error, and reconnects with a growing delay', () async {
    final rig = _Rig();
    final got = <int>[];
    final errors = <Object>[];
    final sub = rig.feed.stream.listen(got.add, onError: errors.add);
    await _tick();
    rig.conn.onLive();
    await _tick();
    expect(rig.conns, hasLength(1));

    rig.conn.onFail('channelError'); // 1st drop
    await _tick(60);
    expect(rig.conns, hasLength(2), reason: 'reconnected');
    expect(rig.conns.first.closed, isTrue);
    rig.conn.onFail('timedOut'); // fails again before it ever got live
    await _tick(25);
    expect(rig.conns, hasLength(2), reason: 'the second delay is longer than the first');
    await _tick(60);
    expect(rig.conns, hasLength(3));
    final gap1 = rig.openTimes[1].difference(rig.openTimes[0]);
    final gap2 = rig.openTimes[2].difference(rig.openTimes[1]);
    expect(gap2, greaterThan(gap1));

    expect(errors, isEmpty, reason: 'data was on screen: the UI must not see an error');
    expect(got, isNotEmpty);
    expect(got.last, 1);
    await sub.cancel();
  });

  test('going live again after a drop resets the delay and re-reads', () async {
    final rig = _Rig();
    final got = <int>[];
    final sub = rig.feed.stream.listen(got.add);
    await _tick();
    rig.conn.onLive();
    rig.conn.onFail('closed');
    await _tick(60);
    rig.value = 9;
    rig.conn.onLive();
    await _tick();
    expect(got.last, 9);
    await sub.cancel();
  });

  test('an error reaches the UI only while nothing has loaded, and the feed keeps trying', () async {
    final rig = _Rig();
    rig.readError = 'offline';
    final got = <int>[];
    final errors = <Object>[];
    final sub = rig.feed.stream.listen(got.add, onError: errors.add);
    await _tick(100);
    expect(errors, ['offline'], reason: 'told once, not on every retry');
    expect(rig.reads, greaterThan(1), reason: 'retries');
    rig.readError = null;
    await _tick(150);
    expect(got, isNotEmpty);
    expect(got.last, 1);
    expect(rig.conns, isNotEmpty);
    await sub.cancel();
  });

  test('a failed read later on keeps the last data and tries again', () async {
    final rig = _Rig();
    final got = <int>[];
    final errors = <Object>[];
    final sub = rig.feed.stream.listen(got.add, onError: errors.add);
    await _tick();
    rig.conn.onLive();
    await _tick();
    rig.readError = 'offline';
    rig.conn.onChange();
    await _tick(30);
    expect(errors, isEmpty);
    rig.readError = null;
    rig.value = 4;
    await _tick(150);
    expect(got.last, 4);
    await sub.cancel();
  });

  test('many listeners share one channel; it closes with the last one; a new listener starts from a fresh read', () async {
    final rig = _Rig();
    final a = <int>[];
    final b = <int>[];
    final subA = rig.feed.stream.listen(a.add);
    await _tick();
    final subB = rig.feed.stream.listen(b.add);
    await _tick();
    expect(rig.conns, hasLength(1));
    expect(rig.reads, 1);
    expect(b, [1], reason: 'a late listener gets the value at once');

    await subA.cancel();
    expect(rig.conn.closed, isFalse);
    await subB.cancel();
    await _tick();
    expect(rig.conn.closed, isTrue);

    rig.value = 3;
    final c = <int>[];
    final subC = rig.feed.stream.listen(c.add);
    await _tick();
    expect(c, [3], reason: 'no stale value from before');
    expect(rig.conns, hasLength(2));
    await subC.cancel();
  });

  test('nothing runs after the last listener left (no reconnect, no timers)', () async {
    final rig = _Rig(refreshEvery: const Duration(milliseconds: 20));
    final sub = rig.feed.stream.listen((_) {});
    await _tick();
    rig.conn.onFail('channelError');
    await sub.cancel();
    final reads = rig.reads;
    await _tick(150);
    expect(rig.reads, reads);
    expect(rig.conns, hasLength(1));
  });
}

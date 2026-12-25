import 'dart:async';

import 'package:asani_core/asani_core.dart';

/// One open Realtime channel. [close] must be safe to call twice.
abstract interface class LiveConnection {
  Future<void> close();
}

/// Opens a channel for a [LiveFeed]. Call [onChange] for every change that matters, [onLive] once the channel is
/// really live (joined and listening), and [onFail] when it drops (channelError, timedOut, closed by the server).
typedef LiveOpen = LiveConnection Function({
  required void Function() onChange,
  required void Function() onLive,
  required void Function(Object error) onFail,
});

/// A live value for the UI (D-52 data layer): read first, then keep it up to date.
///
/// 1. [read] runs first, so there is data before the channel is up (and it is the only row, not a whole table).
/// 2. The channel is opened after that. A change that lands between the read and the channel going live would be
///    lost, so [read] runs again when the channel reports live (about 290 ms after "joined" on a fast network).
/// 3. Every change re-reads. [refreshEvery] adds a safety net re-read for screens that must not go stale.
/// 4. When the channel fails or a read fails, the last value stays on screen and the feed reconnects after a
///    growing delay ([backoff]). An error goes to the listener only while nothing has loaded yet.
///
/// Many listeners share one channel; the channel closes when the last one cancels, and the next listener starts
/// again from a fresh read.
class LiveFeed<T> {
  LiveFeed({
    required this.read,
    required this.open,
    this.refreshEvery,
    this.backoff = const [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4), Duration(seconds: 8), Duration(seconds: 15), Duration(seconds: 30)],
  });

  final Future<T> Function() read;
  final LiveOpen open;
  final Duration? refreshEvery;
  final List<Duration> backoff;

  final _listeners = <MultiStreamController<T>>[];
  bool _active = false;
  int _run = 0; // bumps on every start / stop so late answers from an old run are ignored
  bool _has = false;
  T? _value;
  Object? _error;
  bool _reading = false;
  bool _again = false;
  int _failures = 0;
  Timer? _retry;
  Timer? _refresh;
  LiveConnection? _conn;

  /// How many times the channel was opened in this run (for tests).
  int opened = 0;

  Stream<T> get stream => Stream<T>.multi((c) {
        _listeners.add(c);
        if (_has) {
          c.add(_value as T);
        } else if (_error != null) {
          c.addError(_error!);
        }
        if (_listeners.length == 1) _start();
        c.onCancel = () {
          _listeners.remove(c);
          if (_listeners.isEmpty) _stop();
        };
      });

  void _start() {
    _active = true;
    final run = ++_run;
    _failures = 0;
    _has = false;
    _value = null;
    _error = null;
    if (refreshEvery != null) {
      _refresh = Timer.periodic(refreshEvery!, (_) {
        if (_active && _has) _reread();
      });
    }
    _firstRead(run);
  }

  void _stop() {
    _active = false;
    _run++;
    _retry?.cancel();
    _refresh?.cancel();
    _retry = _refresh = null;
    final c = _conn;
    _conn = null;
    _reading = false;
    _again = false;
    _has = false;
    _value = null;
    _error = null;
    c?.close().catchError((Object e) => AppLogger.warn('Live feed close: $e'));
  }

  Future<void> _firstRead(int run) async {
    try {
      final v = await read();
      if (run != _run) return;
      _deliver(v);
      _connect(run);
    } catch (e) {
      if (run != _run) return;
      _fail(run, e);
    }
  }

  void _connect(int run) {
    if (run != _run) return;
    opened++;
    try {
      _conn = open(
        onChange: () {
          if (run == _run) _reread();
        },
        onLive: () {
          if (run != _run) return;
          _failures = 0;
          _reread(); // catch up on whatever happened between the first read and "live"
        },
        onFail: (e) {
          if (run == _run) _fail(run, e);
        },
      );
    } catch (e) {
      _fail(run, e);
    }
  }

  /// Read again; changes that arrive while a read runs are folded into one more read.
  Future<void> _reread() async {
    if (!_active) return;
    if (_reading) {
      _again = true;
      return;
    }
    final run = _run;
    _reading = true;
    try {
      do {
        _again = false;
        final v = await read();
        if (run != _run) return;
        _deliver(v);
      } while (_again);
    } catch (e) {
      if (run == _run) _fail(run, e);
    } finally {
      if (run == _run) _reading = false;
    }
  }

  void _deliver(T v) {
    _has = true;
    _value = v;
    _error = null;
    for (final c in [..._listeners]) {
      c.add(v);
    }
  }

  /// Keep the last value, tell the UI only when there is none, and try again after a growing delay.
  void _fail(int run, Object e) {
    if (run != _run) return;
    AppLogger.warn('Live feed failed: $e');
    if (!_has && _error == null) {
      _error = e;
      for (final c in [..._listeners]) {
        c.addError(e);
      }
    }
    final old = _conn;
    _conn = null;
    old?.close().catchError((Object _) {});
    _reading = false;
    final delay = backoff[_failures < backoff.length ? _failures : backoff.length - 1];
    _failures++;
    _retry?.cancel();
    _retry = Timer(delay, () async {
      if (run != _run) return;
      if (_has) {
        // Data is on screen: read, then open the channel again.
        try {
          final v = await read();
          if (run != _run) return;
          _deliver(v);
          _connect(run);
        } catch (err) {
          _fail(run, err);
        }
      } else {
        _firstRead(run);
      }
    });
  }
}

// D-98: after the internet comes back (or the network changes, or the app returns after a while),
// live data opens its feed again by itself; nobody has to refresh a screen by hand.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/core/net/connectivity.dart';
import 'package:patient_app/data/providers.dart';
import 'package:patient_app/data/repositories/repositories.dart';

class _Clinics extends Fake implements ClinicRepository {
  int opened = 0;
  final feeds = <StreamController<List<String>>>[];

  @override
  Stream<List<String>> watchCities() {
    opened++;
    final c = StreamController<List<String>>();
    feeds.add(c);
    return c.stream;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('D-98 a live feed is opened again on reconnect and the last data stays shown', () async {
    final repo = _Clinics();
    final container = ProviderContainer(overrides: [clinicRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(container.dispose);
    final sub = container.listen(citiesProvider, (_, _) {});
    addTearDown(sub.close);

    await Future<void>.delayed(Duration.zero);
    expect(repo.opened, 1);
    repo.feeds.last.add(['Lahore']);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(citiesProvider).value, ['Lahore']);

    // The old feed died while offline; the internet is back.
    repo.feeds.last.addError(Exception('channelError'));
    container.read(reconnectProvider.notifier).now();
    await Future<void>.delayed(Duration.zero);
    expect(repo.opened, 2, reason: 'a new feed was opened');
    expect(container.read(citiesProvider).value, ['Lahore'], reason: 'the last data stays on screen meanwhile');

    repo.feeds.last.add(['Karachi', 'Lahore']);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(citiesProvider).value, ['Karachi', 'Lahore']);
    expect(container.read(citiesProvider).hasError, isFalse);
  });
}

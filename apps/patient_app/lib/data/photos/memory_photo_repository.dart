import 'dart:async';
import 'dart:typed_data';

import '../repositories/repositories.dart';

/// Demo mode and tests: photos live in memory for as long as the app runs.
class MemoryPhotoRepository implements PhotoRepository {
  final _photos = <String, Uint8List>{};
  final _stamps = <String, DateTime>{};
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<Map<String, DateTime>> watchStamps() {
    late final StreamController<Map<String, DateTime>> controller;
    StreamSubscription<void>? changes;
    controller = StreamController<Map<String, DateTime>>(
      onListen: () {
        controller.add(Map.of(_stamps));
        changes = _changes.stream.listen((_) => controller.add(Map.of(_stamps)));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<Uint8List?> load(String patientId, DateTime stamp) async => _photos[patientId];

  @override
  Future<void> save(String patientId, Uint8List jpeg) async {
    _photos[patientId] = jpeg;
    _stamps[patientId] = DateTime.now();
    _changes.add(null);
  }

  @override
  Future<void> remove(String patientId) async {
    _photos.remove(patientId);
    _stamps.remove(patientId);
    _changes.add(null);
  }

  @override
  Future<void> removeAll() async {
    _photos.clear();
    _stamps.clear();
    _changes.add(null);
  }
}

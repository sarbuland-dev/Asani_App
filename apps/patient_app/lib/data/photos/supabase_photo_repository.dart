import 'dart:async';
import 'dart:typed_data';

import 'package:asani_core/asani_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import '../../core/errors/app_exception.dart';
import '../repositories/repositories.dart';

/// Profile photos on Supabase (D-87, board P17). The file is one small JPEG in the private bucket
/// `patient-photos`, at `<login id>/<patient id>.jpg`; `patient_photos` says who has one and when it
/// changed. Only the account that owns the profile can read or write either (see the migration):
/// clinics and other accounts cannot.
class SupabasePhotoRepository implements PhotoRepository {
  static const _bucket = 'patient-photos';

  SupabaseClient get _db => Supabase.instance.client;
  String? get _uid => _db.auth.currentUser?.id;

  /// 'profileId@stamp' → bytes, so a photo is downloaded once until it changes.
  final _cache = <String, Uint8List>{};

  static bool _isNetwork(Object e) {
    final s = e.toString();
    return s.contains('SocketException') ||
        s.contains('ClientException') ||
        s.contains('Failed host lookup') ||
        s.contains('Connection refused') ||
        s.contains('XMLHttpRequest error') ||
        e is TimeoutException;
  }

  static AppException _map(Object e, String fallback) {
    if (_isNetwork(e)) return const AppException('offline', 'No internet connection. Please try again.');
    AppLogger.warn('photo failed: $e');
    return AppException('photo-failed', fallback);
  }

  String _path(String uid, String patientId) => '$uid/$patientId.jpg';

  @override
  Stream<Map<String, DateTime>> watchStamps() {
    final uid = _uid;
    if (uid == null) return Stream.value(const {});
    // No filter: the owner column is a uuid (Realtime filters on those never fire); RLS already limits the rows.
    return _db.from('patient_photos').stream(primaryKey: ['patient_id']).map((rows) => {
          for (final r in rows)
            if (r['owner_uid'] == uid) r['patient_id'] as String: DateTime.parse(r['updated_at'] as String),
        });
  }

  @override
  Future<Uint8List?> load(String patientId, DateTime stamp) async {
    final uid = _uid;
    if (uid == null) return null;
    final key = '$patientId@${stamp.toIso8601String()}';
    final cached = _cache[key];
    if (cached != null) return cached;
    try {
      final bytes = await _db.storage.from(_bucket).download(_path(uid, patientId));
      _cache
        ..removeWhere((k, _) => k.startsWith('$patientId@'))
        ..[key] = bytes;
      return bytes;
    } catch (e) {
      AppLogger.warn('photo download failed: $e');
      return null;
    }
  }

  @override
  Future<void> save(String patientId, Uint8List jpeg) async {
    final uid = _uid;
    if (uid == null) throw AppException.sessionExpired;
    try {
      await _db.storage
          .from(_bucket)
          .uploadBinary(_path(uid, patientId), jpeg, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      await _db.rpc('set_patient_photo', params: {'p_patient_id': patientId});
    } catch (e) {
      throw _map(e, 'Could not save the photo. Please try again.');
    }
  }

  @override
  Future<void> remove(String patientId) async {
    final uid = _uid;
    if (uid == null) throw AppException.sessionExpired;
    try {
      await _db.storage.from(_bucket).remove([_path(uid, patientId)]);
      await _db.rpc('remove_patient_photo', params: {'p_patient_id': patientId});
      _cache.removeWhere((k, _) => k.startsWith('$patientId@'));
    } catch (e) {
      throw _map(e, 'Could not remove the photo. Please try again.');
    }
  }

  @override
  Future<void> removeAll() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final files = await _db.storage.from(_bucket).list(path: uid);
      if (files.isNotEmpty) await _db.storage.from(_bucket).remove([for (final f in files) '$uid/${f.name}']);
      _cache.clear();
    } catch (e) {
      // Not worth stopping a deletion for; the account's database rows go with it.
      AppLogger.warn('removing all photos failed: $e');
    }
  }
}

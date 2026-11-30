import 'dart:convert';

import 'package:asani_core/asani_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/token/slip_card.dart';

/// The copy kept on the phone so a token can be shown without internet (D-74):
/// today's and upcoming token slips of one account, and when they were read.
class SavedTokens {
  const SavedTokens({required this.uid, required this.updatedAt, required this.slips});

  final String uid;
  final DateTime updatedAt;
  final List<SlipData> slips;

  /// Today's and later ones, soonest first; a passed day is not shown.
  List<SlipData> from(String today) => slips.where((s) => s.date.compareTo(today) >= 0).toList()
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.label.compareTo(b.label);
    });

  Map<String, Object?> toJson() => {
        'uid': uid,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'slips': [for (final s in slips) s.toJson()],
      };

  static SavedTokens fromJson(Map<String, dynamic> m) => SavedTokens(
        uid: m['uid'] as String,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updatedAt'] as int),
        slips: [for (final s in m['slips'] as List) SlipData.fromJson(s as Map<String, dynamic>)],
      );
}

class OfflineStore {
  static const key = 'offline_tokens_v1';

  // One write after another, so a late save can never undo a later clear.
  Future<void> _last = Future.value();

  Future<void> _next(Future<void> Function(SharedPreferences p) job) {
    return _last = _last.then((_) async {
      try {
        await job(await SharedPreferences.getInstance());
      } catch (e, st) {
        AppLogger.error('Could not update the saved tokens', e, st);
      }
    });
  }

  Future<void> save(SavedTokens tokens) => _next((p) => p.setString(key, jsonEncode(tokens.toJson())));

  Future<void> clear() => _next((p) => p.remove(key));

  /// Only [uid]'s own copy; null when there is none.
  Future<SavedTokens?> load(String uid) async {
    await _last;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return null;
      final saved = SavedTokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return saved.uid == uid ? saved : null;
    } catch (e, st) {
      AppLogger.error('Could not read the saved tokens', e, st);
      return null;
    }
  }
}

final offlineStoreProvider = Provider<OfflineStore>((ref) => OfflineStore());

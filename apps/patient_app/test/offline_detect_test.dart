// D-74: the real Supabase login code, with a fake network. Opening the app
// without internet gives "offline"; an app already in use is left as it is.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/repositories/repositories.dart';
import 'package:patient_app/data/supabase/supabase_auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

String _session() {
  String part(Map<String, Object> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
  return jsonEncode({
    'access_token': '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': 'u1', 'exp': exp})}.c2ln',
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'test-refresh',
    'user': {'id': 'u1', 'aud': 'authenticated', 'email': 'ali@example.com', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-11-01T00:00:00Z'},
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 400 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'timed out');
  }

  test('no internet while opening gives offline, and it recovers by itself', () async {
    SharedPreferences.setMockInitialValues({});
    var online = false;
    final client = SupabaseClient(
      'http://asani.test',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit),
      httpClient: MockClient((request) async {
        if (!online) throw http.ClientException('Failed host lookup', request.url);
        // A signed-in login that has not set up a profile yet.
        return http.Response('[]', 200, headers: {'content-type': 'application/json'}, request: request);
      }),
    );
    final repo = SupabaseAuthRepository(await DemoBackend.create(), client: client);
    final seen = <AuthStatus>[];
    final sub = repo.watchAuth().listen((s) => seen.add(s.status));
    addTearDown(() async {
      await sub.cancel();
      repo.dispose();
      await client.dispose();
    });

    await client.auth.setInitialSession(_session());
    await until(() => seen.contains(AuthStatus.offline));
    expect(seen, isNot(contains(AuthStatus.signedOut)));
    expect(repo.current.offlineUid, 'u1');

    // "Try again" without internet stays offline.
    await repo.retryAccount();
    expect(repo.current.status, AuthStatus.offline);

    online = true;
    await until(() => repo.current.status == AuthStatus.needsProfile);

    // Once the app is open, losing the internet changes nothing.
    online = false;
    await repo.retryAccount();
    expect(repo.current.status, AuthStatus.needsProfile);
    expect(seen.where((s) => s == AuthStatus.offline).length, greaterThanOrEqualTo(1));
    expect(seen.last, AuthStatus.needsProfile);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

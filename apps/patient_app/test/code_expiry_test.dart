// D-78: the app accepts a login code for 1 minute. The real Supabase login
// code, with a fake network and a clock the test moves.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:patient_app/core/errors/app_exception.dart';
import 'package:patient_app/data/demo/demo_backend.dart';
import 'package:patient_app/data/supabase/supabase_auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('after 1 minute the code is refused without asking the server', () async {
    SharedPreferences.setMockInitialValues({});
    var checks = 0;
    var now = DateTime(2026, 12, 1, 12);
    final client = SupabaseClient(
      'http://asani.test',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/verify')) {
          checks++;
          return http.Response(jsonEncode({'code': 403, 'error_code': 'otp_expired', 'msg': 'Token has expired or is invalid'}), 403,
              headers: {'content-type': 'application/json'}, request: request);
        }
        return http.Response('{}', 200, headers: {'content-type': 'application/json'}, request: request);
      }),
    );
    final repo = SupabaseAuthRepository(await DemoBackend.create(), client: client, clock: () => now);
    addTearDown(() async {
      repo.dispose();
      await client.dispose();
    });
    Matcher fails(AppException e) => throwsA(isA<AppException>().having((x) => x.code, 'code', e.code));

    await repo.sendEmailOtp('ali@example.com');

    // Inside the minute the server is asked (here it says the code is wrong).
    now = now.add(const Duration(seconds: 59));
    await expectLater(repo.verifyEmailOtp('ali@example.com', '123456'), fails(AppException.wrongCode));
    expect(checks, 1);

    now = now.add(const Duration(seconds: 2));
    await expectLater(repo.verifyEmailOtp('ali@example.com', '123456'), fails(AppException.codeExpired));
    expect(checks, 1, reason: 'an old code is not even sent');

    // A new code starts a new minute.
    await repo.sendEmailOtp('ali@example.com');
    await expectLater(repo.verifyEmailOtp('ali@example.com', '123456'), fails(AppException.wrongCode));
    expect(checks, 2);
  });
}

import 'dart:convert';

/// What an invite or password-reset email link brought to this page. Read from
/// the address before Supabase uses it up (D-79).
class EmailLink {
  const EmailLink({this.type, this.userId, this.tokenHash, this.failed = false});

  /// [fragment] is the part of the address after "#".
  factory EmailLink.parse(String fragment) {
    if (!fragment.contains('=')) return const EmailLink();
    final Map<String, String> p;
    try {
      p = Uri.splitQueryString(fragment.replaceFirst(RegExp(r'^/'), ''));
    } catch (_) {
      return const EmailLink(failed: true);
    }
    // An old or used link arrives as "#error=…&error_code=otp_expired…".
    if (p.containsKey('error') || p.containsKey('error_code')) return const EmailLink(failed: true);
    final type = p['type'];
    if (type != 'invite' && type != 'recovery') return const EmailLink();
    // D-81: "…/confirm#token_hash=…&type=…" has not been used yet; the person presses Continue first.
    final hash = p['token_hash'];
    if (hash != null && hash.isNotEmpty) return EmailLink(type: type, tokenHash: hash);
    return EmailLink(type: type, userId: _subject(p['access_token']));
  }

  final String? type;

  /// Whose login the link carries.
  final String? userId;

  /// Set while the one-time link is still waiting for Continue (D-81).
  final String? tokenHash;
  final bool failed;

  bool get setsPassword => type != null;

  /// Only the link's own login may be asked for a new password: never whoever
  /// happened to be signed in on this browser already.
  bool asksPasswordOf(String? signedInUserId) => setsPassword && userId != null && userId == signedInUserId;

  /// The link did not do what the person clicked it for.
  bool problemFor(String? signedInUserId) => failed || (setsPassword && tokenHash == null && !asksPasswordOf(signedInUserId));

  static String? _subject(String? token) {
    final parts = token?.split('.');
    if (parts == null || parts.length != 3) return null;
    try {
      final body = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      return body is Map ? body['sub'] as String? : null;
    } catch (_) {
      return null;
    }
  }
}

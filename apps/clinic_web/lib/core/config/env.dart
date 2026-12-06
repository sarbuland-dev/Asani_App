/// Build-time settings (`--dart-define`):
///
/// ```
/// flutter run -d chrome                                                   # demo backend (in-memory)
/// flutter run -d chrome --web-port 8092 --dart-define=BACKEND=supabase    # Supabase asani-dev (D-52)
/// ```
abstract final class Env {
  static const String backend = String.fromEnvironment('BACKEND', defaultValue: 'demo');
  static const String env = String.fromEnvironment('ENV', defaultValue: 'dev');

  static bool get useSupabase => backend == 'supabase';

  /// The Super Admin login of the /admin page, which asks only for the password (D-75, D-77).
  /// An address, not a secret: the password is checked by the server and is never in the code.
  static String get adminEmail {
    const set = String.fromEnvironment('ADMIN_EMAIL');
    if (set.isNotEmpty) return set;
    return useSupabase ? 'asanisupport@gmail.com' : 'admin@asani.app';
  }
  static bool get isProd => env == 'prod';

  /// Which site this page is served from: the Super Admin site (asani-admin-web.vercel.app, or admin.… later),
  /// the clinic site, or any (localhost and tests, where both sides work). Two sites keep two saved logins.
  static SiteKind get site {
    final host = Uri.base.host;
    if (host.isEmpty || host == 'localhost' || host == '127.0.0.1' || host.endsWith('.localhost')) return SiteKind.any;
    return host.startsWith('admin.') || host.startsWith('asani-admin') ? SiteKind.admin : SiteKind.clinic;
  }

  /// Supabase project (D-52). Public values (RLS protects the data). Defaults = asani-dev.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://lgnbxxcmogbbzmuqyrgu.supabase.co');
  static const String supabaseKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: 'sb_publishable_Hgin4aABXeUBXqu02QODMg_81Loge4G');
}

enum SiteKind { any, clinic, admin }

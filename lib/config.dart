import 'dart:io' show Platform;

/// Runtime config, injected via `--dart-define-from-file=env.json`.
/// The anon key is client-safe (RLS is the boundary); never put secrets here.
class Config {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String apiBase = String.fromEnvironment(
    'API_BASE',
    // Cloudflare Worker relay in front of the Vercel backend. Some ISPs have a
    // Path-MTU black hole to Vercel's *.vercel.app anycast IPs (small packets
    // pass, real HTTPS payloads are silently dropped → timeouts / blank feed);
    // Cloudflare's edge is reachable on those networks and relays to Vercel.
    // Origin + deploy steps: clustez repo deploy/cloudflare-relay/.
    defaultValue: 'https://clusternews-api.constantserviceus.workers.dev/api/v1',
  );

  /// Google OAuth clients for NATIVE in-app sign-in (signInWithIdToken — no
  /// browser round-trip). Web client = the one in Supabase's Google provider
  /// (the id-token audience); iOS client = "News Signal iOS" for com.newssignal.app (2026-10-25);
  /// its reversed id is the URL scheme in Info.plist — keep the two in sync.
  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const String googleIosClientId =
      String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Android needs no client id in code — its OAuth client is discovered by
  /// package name + signing SHA-1 registered in the Google Cloud project.
  static bool get hasNativeGoogle =>
      googleWebClientId.isNotEmpty &&
      (!Platform.isIOS || googleIosClientId.isNotEmpty);
}

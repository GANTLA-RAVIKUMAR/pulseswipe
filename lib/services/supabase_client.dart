// The ONE client seam for Supabase in the Flutter app
// (set-up-supabase skill, step 7 — adapted from browser.ts to Dart).
//
// Rules enforced here:
//   * Only the PUBLISHABLE key (sb_publishable_...) may be used in the app.
//     A secret key (sb_secret_...) is rejected at startup — it belongs on
//     a server only and must never reach a client bundle.
//   * Missing config is not an error: the app falls back to demo data so
//     the prototype always runs (locally and in CI without secrets).
//   * Values come from --dart-define (CI/host env), never hardcoded.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PulseSupabase {
  PulseSupabase._();

  /// The initialized client, set by [init] when configured.
  static SupabaseClient? client;

  static const String _url = String.fromEnvironment('SUPABASE_URL');
  static const String _publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get isConfigured => _url.isNotEmpty && _publishableKey.isNotEmpty;

  /// Returns a human-readable problem, or null when config looks valid.
  static String? validate() {
    if (_url.isEmpty || _publishableKey.isEmpty) {
      return 'SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY not set';
    }
    if (_publishableKey.startsWith('sb_secret_')) {
      return 'SUPABASE_PUBLISHABLE_KEY looks like a SECRET key — '
          'refusing to start. Secret keys are server-only.';
    }
    if (!_publishableKey.startsWith('sb_publishable_') &&
        !_publishableKey.startsWith('eyJ')) {
      return 'SUPABASE_PUBLISHABLE_KEY has an unexpected format '
          '(expected sb_publishable_... from Project Settings > API Keys)';
    }
    final uri = Uri.tryParse(_url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return 'SUPABASE_URL must be an http(s) URL';
    }
    return null;
  }

  /// Initializes Supabase when configured; otherwise returns null and the
  /// app keeps running on demo data.
  static Future<SupabaseClient?> init() async {
    final problem = validate();
    if (problem != null) {
      debugPrint('Supabase disabled (demo data): $problem');
      return null;
    }
    try {
      // Probe plugin storage first: some mobile / in-app browsers throw
      // when SharedPreferences (localStorage) is accessed, which would
      // otherwise abort initialize() and leave the client null — making
      // Google sign-in report "not connected" on those devices.
      await SharedPreferences.getInstance();
      await Supabase.initialize(url: _url, publishableKey: _publishableKey);
    } catch (e) {
      debugPrint(
        'Supabase init with persistent storage failed ($e); '
        'retrying with in-memory session storage',
      );
      await Supabase.initialize(
        url: _url,
        publishableKey: _publishableKey,
        authOptions: FlutterAuthClientOptions(
          persistSession: false,
          autoRefreshToken: false,
          localStorage: const EmptyLocalStorage(),
          pkceAsyncStorage: _MemoryPkceStorage(),
        ),
      );
    }
    client = Supabase.instance.client;
    debugPrint('Supabase connected');
    return client;
  }
}

/// In-memory PKCE verifier storage for the fallback init path above
/// (used only when device storage is unavailable; sessions then do
/// not survive an app restart, but sign-in still works).
class _MemoryPkceStorage implements GotrueAsyncStorage {
  final Map<String, String> _items = {};

  @override
  Future<String?> getItem({required String key}) async => _items[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _items[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _items.remove(key);
  }
}

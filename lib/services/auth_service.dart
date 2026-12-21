// Google-only sign-in (Supabase Auth).
//
// New users sign in with Google only — no password accounts. Sharing a
// post never requires sign-in (handled in the UI: share sheet does not
// check auth). The Google provider must be enabled in the Supabase
// Dashboard (Authentication → Providers → Google) with a Google Cloud
// OAuth client; redirect URL: <project>.supabase.co/auth/v1/callback
// plus this app's site URL / pulseswipe://login-callback.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client.dart';

class PulseAuth {
  PulseAuth._();

  static SupabaseClient? get _client => PulseSupabase.client;

  static bool get isAvailable => _client != null;
  static bool get isSignedIn => _client?.auth.currentUser != null;
  static String? get email => _client?.auth.currentUser?.email;
  static String? get userId => _client?.auth.currentUser?.id;

  /// Google display name when available (used for the profile name).
  static String? get displayName {
    final meta = _client?.auth.currentUser?.userMetadata;
    if (meta == null) return null;
    final value = meta['full_name'] ?? meta['name'];
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static Stream<AuthState> get authStateChanges =>
      _client?.auth.onAuthStateChange ?? const Stream<AuthState>.empty();

  /// Starts Google OAuth. On web the browser redirects to Google and
  /// back to this site (session picked up automatically on return).
  /// On mobile it opens the browser and returns via
  /// pulseswipe://login-callback.
  static Future<void> signInWithGoogle() async {
    var client = _client;
    if (client == null) {
      // Lazy retry: startup init may have failed transiently (e.g.
      // storage blocked in an in-app browser) — try once more now.
      client = await PulseSupabase.init();
    }
    if (client == null) {
      throw Exception(
        'Google sign-in is not available right now. Please try again later.',
      );
    }
    final redirectTo = kIsWeb
        ? Uri.base.replace(queryParameters: {}, fragment: '').toString()
        : 'pulseswipe://login-callback';
    await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectTo,
    );
  }

  static Future<void> signOut() async {
    await _client?.auth.signOut();
  }
}

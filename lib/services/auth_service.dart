// Accounts (Supabase Auth): Google, or a username with a password.
//
// Username accounts are created by the `accounts` Edge Function, which asks
// for no email, phone number or code. Sharing a
// post never requires sign-in (handled in the UI: share sheet does not
// check auth). The Google provider must be enabled in the Supabase
// Dashboard (Authentication → Providers → Google) with a Google Cloud
// OAuth client; redirect URL: <project>.supabase.co/auth/v1/callback
// plus this app's site URL / pulseswipe://login-callback.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_service.dart';
import 'supabase_client.dart';

/// Why signing up or in failed; [code] is a key of the app's words.
class AccountError implements Exception {
  const AccountError(this.code);

  final String code;

  @override
  String toString() => 'AccountError($code)';
}

class PulseAuth {
  PulseAuth._();

  static SupabaseClient? get _client => PulseSupabase.client;

  static bool get isAvailable => _client != null;
  static bool get isSignedIn => _client?.auth.currentUser != null;
  static const String _usernameDomain = '@users.instanews.live';

  static bool get isUsernameAccount =>
      _client?.auth.currentUser?.email?.endsWith(_usernameDomain) ?? false;

  /// What to call the signed-in account: the Google address or `@username`.
  static String? get accountLabel {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    if (!isUsernameAccount) return user.email ?? displayName ?? 'Account';
    return ProfileService.current?.handle ?? displayName ?? 'Account';
  }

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
    // Lazy retry: startup init may have failed transiently (e.g.
    // storage blocked in an in-app browser) — try once more now.
    client ??= await PulseSupabase.init();
    if (client == null) {
      throw Exception(
        'Google sign-in is not available right now. Please try again later.',
      );
    }
    final redirectTo = kIsWeb
        ? Uri.base
              .replace(path: '/', queryParameters: {}, fragment: '')
              .toString()
        : 'pulseswipe://login-callback';
    await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectTo,
    );
  }

  static Future<SupabaseClient> _connected() async {
    final client = _client ?? await PulseSupabase.init();
    if (client == null) throw const AccountError('try_later');
    return client;
  }

  /// Creates an account and signs in to it.
  static Future<void> signUp({
    required String name,
    required String username,
    required String password,
  }) async {
    final client = await _connected();
    final String email;
    try {
      final response = await client.functions.invoke(
        'accounts',
        body: {'name': name, 'username': username, 'password': password},
      );
      email = (response.data as Map)['email'] as String;
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] : null;
      throw AccountError(code is String ? code : 'try_later');
    }
    await client.auth.signInWithPassword(email: email, password: password);
  }

  static Future<void> logIn({
    required String username,
    required String password,
  }) async {
    final client = await _connected();
    final email = await client.rpc(
      'login_id',
      params: {'p_username': username},
    );
    if (email is! String) throw const AccountError('wrong_login');
    try {
      await client.auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (e) {
      throw AccountError(
        e.code == 'invalid_credentials' ? 'wrong_login' : 'try_later',
      );
    }
  }

  static Future<void> signOut() async {
    await _client?.auth.signOut();
  }
}

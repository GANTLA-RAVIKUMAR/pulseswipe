// Signed-in user's own profile row (public.profiles, auth_uid linked).
//
// After Google sign-in the app ensures exactly one profiles row exists
// for the auth user — creating it with a generated unique handle when
// this is the first sign-in. Username edits go through
// [changeUsername], which runs the client-side rules first (instant
// feedback) and then lets the database trigger be the final judge
// (uniqueness, vulgar words, one-change-per-24h).

import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client.dart';
import 'username_rules.dart';

/// The signed-in user's profile as stored in `public.profiles`.
class OwnProfile {
  const OwnProfile({
    required this.id,
    required this.name,
    required this.handle,
    this.handleChangedAt,
    this.avatar,
  });

  /// profiles.id (text PK; for real users it mirrors the auth uid).
  final String id;
  final String name;

  /// Stored handle WITH the leading '@'.
  final String handle;
  final DateTime? handleChangedAt;

  /// See avatars.dart: a drawn avatar or the address of an uploaded photo.
  final String? avatar;

  /// 24h cooldown left after the last handle change, or null when the
  /// user may change their username right now.
  Duration? get cooldownRemaining {
    final changed = handleChangedAt;
    if (changed == null) return null;
    final remaining = changed
        .add(const Duration(hours: 24))
        .difference(DateTime.now().toUtc());
    return remaining.isNegative ? null : remaining;
  }

  bool get canChangeUsername => cooldownRemaining == null;
}

/// Result of a username change attempt; [error] is user-facing copy.
class UsernameChangeResult {
  const UsernameChangeResult.ok(this.profile) : error = null;
  const UsernameChangeResult.fail(this.error) : profile = null;

  final OwnProfile? profile;
  final String? error;

  bool get ok => error == null;
}

class ProfileService {
  ProfileService._();

  /// Set by the app shell after the first successful load so repeated
  /// ensureProfile calls are cheap no-ops within the session.
  static OwnProfile? current;

  static SupabaseClient? get _client => PulseSupabase.client;

  static OwnProfile _fromRow(Map<String, dynamic> row) {
    return OwnProfile(
      id: row['id'] as String? ?? '',
      name: row['name'] as String? ?? 'You',
      handle: row['handle'] as String? ?? unknownHandle,
      handleChangedAt: row['handle_changed_at'] == null
          ? null
          : DateTime.tryParse(row['handle_changed_at'].toString())?.toUtc(),
      avatar: row['avatar'] as String?,
    );
  }

  /// Loads (or creates) the signed-in user's profiles row.
  ///
  /// Returns null when signed out or Supabase is unavailable. Never
  /// throws for the common paths — a failed ensure must not break the
  /// demo/guest experience.
  static Future<OwnProfile?> ensureProfile() async {
    final client = _client;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;
    if (current != null && current!.id == user.id) return current;

    try {
      final rows = await client
          .from('profiles')
          .select('id,name,handle,handle_changed_at,avatar')
          .eq('auth_uid', user.id)
          .limit(1);
      if (rows.isNotEmpty) {
        current = _fromRow(rows.first);
        return current;
      }
    } catch (_) {
      // Fall through to creation; if that also fails we return null
      // and the UI keeps showing the guest handle.
    }

    final meta = user.userMetadata ?? const <String, dynamic>{};
    final displayName =
        (meta['full_name'] ?? meta['name'] ?? meta['email'] ?? 'You')
            .toString()
            .trim();
    final safeName = displayName.isEmpty ? 'You' : displayName;

    // Generate a unique handle, retrying with numeric suffixes on 23505
    // collisions so a second user with the same display name never stays
    // trapped on the guest handle.
    final taken = <String>{'you', 'instanews', 'admin'};
    for (var attempt = 0; attempt < 6; attempt++) {
      final candidate = handleFromName(
        safeName,
        isTaken: (c) => taken.contains(c),
      );
      final formatProblem = validateUsername(candidate, isTaken: (_) => false);
      final safeCandidate = formatProblem == null
          ? candidate
          : handleFromName(
              'reader${user.id.replaceAll('-', '').substring(0, 6)}',
              isTaken: (c) => taken.contains(c),
            );
      try {
        final inserted = await client
            .from('profiles')
            .insert({
              'id': user.id,
              'name': safeName,
              'handle': '@$safeCandidate',
              'auth_uid': user.id,
            })
            .select('id,name,handle,handle_changed_at,avatar')
            .single();
        current = _fromRow(inserted);
        return current;
      } on PostgrestException catch (e) {
        if (e.code == '23505') {
          taken.add(safeCandidate);
          // Also check if a parallel tab already created this user's row.
          try {
            final rows = await client
                .from('profiles')
                .select('id,name,handle,handle_changed_at,avatar')
                .eq('auth_uid', user.id)
                .limit(1);
            if (rows.isNotEmpty) {
              current = _fromRow(rows.first);
              return current;
            }
          } catch (_) {}
          continue;
        }
        break;
      } catch (_) {
        break;
      }
    }
    try {
      final rows = await client
          .from('profiles')
          .select('id,name,handle,handle_changed_at,avatar')
          .eq('auth_uid', user.id)
          .limit(1);
      if (rows.isNotEmpty) {
        current = _fromRow(rows.first);
        return current;
      }
    } catch (_) {}
    return null;
  }

  /// Case-insensitive existence check used for instant UI feedback.
  /// Returns false when the check cannot run (offline/demo) so the
  /// server-side unique index remains the decider.
  static Future<bool> isHandleTaken(String normalizedLower) async {
    final client = _client;
    if (client == null) return false;
    try {
      final rows = await client
          .from('profiles')
          .select('id')
          // handle_normalized = lower(handle) and handles are stored
          // WITH the leading '@' (e.g. '@ravi').
          .eq('handle_normalized', '@$normalizedLower')
          .limit(1);
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Changes the signed-in user's username (without '@').
  ///
  /// Client rules run first (format/vulgar/uniqueness/24h cooldown);
  /// the database trigger then re-checks everything and is final.
  static Future<UsernameChangeResult> changeUsername(String raw) async {
    final client = _client;
    final user = client?.auth.currentUser;
    final profile = current;
    if (client == null || user == null || profile == null) {
      return const UsernameChangeResult.fail(
        'Sign in with Google to choose a username.',
      );
    }

    final name = raw.trim().replaceFirst(RegExp(r'^@'), '');
    final normalized = normalizeHandle(name);

    // Same username (case-only difference is still "the same") is a no-op.
    if (profile.handle.toLowerCase() == '@$normalized') {
      return UsernameChangeResult.ok(profile);
    }

    // 24h cooldown (instant client copy; the trigger enforces it too).
    final remaining = profile.cooldownRemaining;
    if (remaining != null) {
      return UsernameChangeResult.fail(
        'Only one username update per day. '
        'You can change it again in ${_formatRemaining(remaining)}.',
      );
    }

    final taken = await isHandleTaken(normalized);
    final formatError = validateUsername(name, isTaken: (_) => taken);
    if (formatError != null) {
      return UsernameChangeResult.fail(formatError);
    }

    try {
      final updated = await client
          .from('profiles')
          .update({'handle': '@$normalized'})
          .eq('auth_uid', user.id)
          .select('id,name,handle,handle_changed_at,avatar')
          .single();
      final next = _fromRow(updated);
      current = next;
      return UsernameChangeResult.ok(next);
    } on PostgrestException catch (e) {
      return UsernameChangeResult.fail(_friendlyDbError(e, normalized));
    } catch (e) {
      return UsernameChangeResult.fail(
        'Could not update username. Please try again.',
      );
    }
  }

  /// Saves [avatar] as the signed-in user's picture.
  static Future<void> saveAvatar(String avatar) async {
    final client = _client!;
    final user = client.auth.currentUser!;
    final previous = current?.avatar ?? '';
    current = _fromRow(
      await client
          .from('profiles')
          .update({'avatar': avatar})
          .eq('auth_uid', user.id)
          .select('id,name,handle,handle_changed_at,avatar')
          .single(),
    );
    final file = previous.split('/avatars/').last;
    if (previous != avatar && file.startsWith('${user.id}/')) {
      try {
        await client.storage.from('avatars').remove([file]);
      } catch (_) {
        // The old photo is no longer shown anywhere.
      }
    }
  }

  /// Uploads a square PNG and returns its address, for [saveAvatar].
  static Future<String> uploadAvatar(Uint8List png) async {
    final client = _client!;
    final path =
        '${client.auth.currentUser!.id}/'
        '${DateTime.now().millisecondsSinceEpoch}.png';
    final bucket = client.storage.from('avatars');
    await bucket.uploadBinary(
      path,
      png,
      fileOptions: const FileOptions(
        contentType: 'image/png',
        cacheControl: '31536000',
      ),
    );
    return bucket.getPublicUrl(path);
  }

  static String _friendlyDbError(PostgrestException e, String normalized) {
    final message = e.message.toLowerCase();
    final detail = e.details.toString().toLowerCase();
    final combined = '$message $detail';
    if (combined.contains('only one username update per day')) {
      return 'Only one username update per day. '
          'Please try again tomorrow.';
    }
    if (combined.contains('vulgar') ||
        combined.contains('reserved') ||
        combined.contains('invalid username')) {
      return 'This username is not allowed. Please choose another.';
    }
    if (e.code == '23505' || combined.contains('unique')) {
      return 'This username is already taken';
    }
    if (combined.contains('row-level security') || e.code == '42501') {
      return 'Could not update username right now. Please sign in again.';
    }
    return 'Could not update username. Please try again.';
  }

  static String _formatRemaining(Duration d) {
    if (d.inHours >= 1) return '${d.inHours}h';
    if (d.inMinutes >= 1) return '${d.inMinutes}m';
    return '${d.inSeconds}s';
  }

  /// Clears the cached profile (call on sign-out).
  static void forget() => current = null;
}

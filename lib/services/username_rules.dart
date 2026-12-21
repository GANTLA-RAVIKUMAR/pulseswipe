// Shared username (handle) rules — client's instant-feedback layer.
//
// The server enforces the SAME rules in a Postgres trigger (see
// supabase/migrations/*_username_rules.sql): format, vulgar list,
// case-insensitive uniqueness, and one change per 24 hours. These
// client checks exist so the user gets immediate, friendly feedback;
// anything they miss is still rejected by the database.
//
// Rule summary (per product requirements):
//   * 3–20 characters
//   * English letters, digits, and only '.' / '_' / '&' as symbols
//   * must start with a letter
//   * no consecutive dots/underscores, no trailing dot/underscore
//   * no vulgar/abusive words anywhere in the name
//   * case-insensitive uniqueness (checked against Supabase profiles)
//   * editable once per 24 hours (handleChangedAt is server-stamped)

/// The reserved handle for the not-signed-in guest identity. Real
/// signed-in users must never end up with this handle.
const String guestHandle = '@you';

/// Sentinel "no profile yet" handle shown behind the scenes for a
/// signed-in user whose profiles row has not loaded/created yet.
const String unknownHandle = '@user';

/// Normalizes a raw handle/name into a stored handle candidate:
/// lowercase, only [a-z0-9._&] kept, runs collapsed, max 20 chars.
String normalizeHandle(String raw) {
  final lowered = raw.trim().toLowerCase();
  final kept = StringBuffer();
  var lastWasSeparator = false;
  for (final rune in lowered.runes) {
    final ch = String.fromCharCode(rune);
    final isLetterOrDigit =
        (rune >= 97 && rune <= 122) || (rune >= 48 && rune <= 57);
    final isSymbol = ch == '.' || ch == '_' || ch == '&';
    if (isLetterOrDigit || ch == '&') {
      kept.write(ch);
      lastWasSeparator = false;
    } else if (isSymbol) {
      if (!lastWasSeparator && kept.isNotEmpty) {
        kept.write(ch);
        lastWasSeparator = true;
      }
    } else if (ch == ' ' || ch == '\t' || ch == '\n') {
      // Word separator in a display name becomes a dot (Sara Verma ->
      // sara.verma); only once, and never at the start.
      if (!lastWasSeparator && kept.isNotEmpty) {
        kept.write('.');
        lastWasSeparator = true;
      }
    }
    // everything else (#, @, non-ASCII letters) is dropped
  }
  var out = kept.toString();
  while (out.endsWith('.') || out.endsWith('_')) {
    out = out.substring(0, out.length - 1);
  }
  if (out.length > 20) out = out.substring(0, 20);
  while (out.endsWith('.') || out.endsWith('_')) {
    out = out.substring(0, out.length - 1);
  }
  return out;
}

/// Builds a handle candidate from a display name (sign-up default):
/// normalized, with a short numeric suffix appended when needed so
/// the result is unique and at least 3 characters long.
String handleFromName(String name, {required bool Function(String) isTaken}) {
  var base = normalizeHandle(name);
  if (base.isEmpty) base = 'user';
  if (base.length < 3) base = '${base}123';
  var candidate = base;
  var suffix = 0;
  while (isTaken(candidate) && suffix < 10000) {
    suffix++;
    final tail = '$suffix';
    final headLength = 20 - tail.length;
    candidate =
        '${base.length > headLength ? base.substring(0, headLength) : base}$tail';
  }
  return candidate;
}

/// Common vulgar/abusive words and leetspeak variants that must never
/// appear inside a username. Kept deliberately broad; the server
/// trigger carries the same list.
const List<String> vulgarUsernameWords = [
  'fuck', 'fck', 'fuxk', 'fuk', 'shit', 'sht', 'bitch', 'btch', 'bastard',
  'asshole', 'arsehole', 'dick', 'dck', 'pussy', 'whore', 'slut', 'sex',
  'porn', 'p0rn', 'nude', 'boob', 'tits', 'penis', 'vagina', 'cum', 'cunt',
  'motherfucker', 'mfucker', 'fucker', 'nigger', 'nigga', 'niggr', 'faggot',
  'retard', 'idiot', 'stupid', 'dumbass', 'jackass', 'arse', 'bloodyhell',
  'chutiya', 'chut', 'madarchod', 'behenchod', 'bhenchod', 'randi', 'gandu',
  'bhosdike', 'bhosdi', 'lund', 'lavde', 'lauda', 'sala', 'kutta', 'kamina',
  'harami', 'bastid', 'bc', 'mc', 'bitchass', 'hoe', 'thot', 'rape', 'rapist',
  'nazi', 'hitler', 'terrorist', 'porno', 'xxx', 'adult', 'escort', 'onlyfans',
  'suck', 'blowjob', 'handjob', 'jizz', 'semen', 'erection', 'horny', 'kinky',
  'fetish', 'bdsm', 'dildo', 'vibrator', 'condom', 'contraceptive',
  // leetspeak spellings
  'f4ck', 'fvck', 'f_v_c_k', 'sh1t', 'b1tch', 'a55', 'a55hole', 'p0rn0',
  's3x', 'sexy', 'n1gga', 'n1gger', 'b00b', 'puss1', 'd1ck', 'c0ck',
];

bool _isSeparatorlessHit(String normalized) {
  final withoutSeparators = normalized.replaceAll(RegExp(r'[._&]'), '');
  for (final word in vulgarUsernameWords) {
    if (word.length >= 3 && withoutSeparators.contains(word)) return true;
    if (normalized.contains(word)) return true;
  }
  return false;
}

/// Validates a username WITHOUT the '@' prefix. Returns an error
/// message to show the user, or null when the format is acceptable.
///
/// [isTaken] optionally checks case-insensitive uniqueness against
/// already-known handles (seed/demo users + DB hits provided by the
/// caller). The database unique index is the final authority.
String? validateUsername(
  String raw, {
  bool Function(String normalizedLower)? isTaken,
}) {
  final name = raw.trim();
  final normalized = normalizeHandle(name);
  if (normalized.isEmpty) {
    return 'Username is required';
  }
  if (normalized.length < 3) {
    return 'Username must be at least 3 characters';
  }
  if (name.length > 20) {
    return 'Username must be 20 characters or less';
  }
  // Raw input may only contain English letters, digits and . _ &
  if (!RegExp(r'^[A-Za-z0-9._&]+$').hasMatch(name)) {
    return 'Only English letters, numbers and . _ & are allowed';
  }
  if (!RegExp(r'^[a-z]').hasMatch(normalized)) {
    return 'Username must start with a letter';
  }
  if (RegExp(r'[._&]{2,}').hasMatch(name) ||
      name.endsWith('.') ||
      name.endsWith('_')) {
    return 'No consecutive symbols, and it cannot end with . or _';
  }
  if (_isSeparatorlessHit(normalized)) {
    return 'This username contains a vulgar word. Please choose another.';
  }
  if (normalized == 'you' ||
      normalized == 'instanews' ||
      normalized == 'admin') {
    return 'This username is reserved';
  }
  if (isTaken != null && isTaken(normalized)) {
    return 'This username is already taken';
  }
  return null;
}

/// Whether [handle] (with '@') belongs to the signed-in user, as
/// opposed to a guest ('@you') or an unloaded profile.
bool isOwnHandle(String handle, String currentHandle) =>
    handle == currentHandle;

/// The handle to display for the current user: their real handle once
/// signed in and loaded, otherwise the guest '@you'.
String resolveCurrentHandle({
  required String? signedInHandle,
  required bool isSignedIn,
}) => isSignedIn && signedInHandle != null && signedInHandle.isNotEmpty
    ? signedInHandle
    : guestHandle;

/// Initial letter for the avatar.
String avatarInitial(String handle) {
  final clean = handle.startsWith('@') ? handle.substring(1) : handle;
  if (clean.isEmpty) return '?';
  return clean[0].toUpperCase();
}

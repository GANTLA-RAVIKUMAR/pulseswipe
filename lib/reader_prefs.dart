// What the reader chose on the welcome screen, kept on this device only.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'places.dart';

class ReaderPrefs {
  const ReaderPrefs({
    this.language,
    this.location = allIndia,
    this.topics = const {},
    this.welcomed = false,
  });

  static const String languageKey = 'pulseswipe_language';
  static const String locationKey = 'pulseswipe_location';
  static const String topicsKey = 'pulseswipe_topics';
  static const String _welcomedKey = 'pulseswipe_welcomed';

  /// Picker display name, or null when never chosen.
  final String? language;
  final String location;

  /// Categories the reader wants first; empty means no preference.
  final Set<NewsCategory> topics;

  /// Whether the welcome screen has been completed.
  final bool welcomed;

  static Set<NewsCategory> parseTopics(List<String>? names) => {
    for (final category in realCategories)
      if (names?.contains(category.name) ?? false) category,
  };

  static Future<ReaderPrefs> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return ReaderPrefs(
        language: prefs.getString(languageKey),
        location: prefs.getString(locationKey) ?? allIndia,
        topics: parseTopics(prefs.getStringList(topicsKey)),
        welcomed: prefs.getBool(_welcomedKey) ?? false,
      );
    } catch (e) {
      // Storage blocked: asking on every visit would only annoy.
      debugPrint('Reader preferences unavailable: $e');
      return const ReaderPrefs(welcomed: true);
    }
  }

  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(languageKey, language ?? 'English');
      await prefs.setString(locationKey, location);
      await prefs.setStringList(topicsKey, [for (final t in topics) t.name]);
      await prefs.setBool(_welcomedKey, welcomed);
    } catch (e) {
      debugPrint('Reader preferences not saved: $e');
    }
  }
}

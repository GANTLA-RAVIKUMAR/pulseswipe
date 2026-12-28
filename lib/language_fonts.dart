// Fonts for the Indian languages: Noto Sans for text, Noto Serif for
// headlines. Each language's files load once, before its text is shown, so
// letters never appear late or change shape.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const Map<String, String> _scriptOf = {
  'te': 'Telugu',
  'hi': 'Devanagari',
  'mr': 'Devanagari',
  'ta': 'Tamil',
  'kn': 'Kannada',
  'ml': 'Malayalam',
  'bn': 'Bengali',
};

/// Fallbacks for every text style; families not loaded yet are ignored.
const List<String> sansFallback = [
  'SansTelugu',
  'SansDevanagari',
  'SansTamil',
  'SansKannada',
  'SansMalayalam',
  'SansBengali',
];

const List<String> serifFallback = [
  'SerifTelugu',
  'SerifDevanagari',
  'SerifTamil',
  'SerifKannada',
  'SerifMalayalam',
  'SerifBengali',
];

/// For the language picker, which shows every language in its own letters.
const TextStyle languageNameStyle = TextStyle(
  fontFamily: 'Inter',
  fontFamilyFallback: [
    'NameTelugu',
    'NameDevanagari',
    'NameTamil',
    'NameKannada',
    'NameMalayalam',
    'NameBengali',
  ],
);

final Map<String, Future<void>> _loading = {};

/// Makes the fonts for language [code] available. Instant when already
/// loaded; on failure the browser's own fonts are used.
Future<void> loadLanguageFonts(String code) {
  final script = _scriptOf[code];
  if (script == null) return Future.value();
  return _loading[script] ??= () async {
    try {
      final sans = FontLoader('Sans$script')
        ..addFont(rootBundle.load('assets/fonts/Sans$script-400.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Sans$script-600.ttf'));
      final serif = FontLoader('Serif$script')
        ..addFont(rootBundle.load('assets/fonts/Serif$script-600.ttf'));
      await Future.wait([sans.load(), serif.load()]);
    } catch (e) {
      debugPrint('Language fonts unavailable: $e');
      unawaited(_loading.remove(script));
    }
  }();
}

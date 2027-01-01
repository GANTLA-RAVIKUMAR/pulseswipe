import 'dart:js_interop';

import '../models.dart';

extension type _InstaStats._(JSObject _) implements JSObject {
  external void story(String title, String url, String category);
  external void event(String name, String method, String? item);
}

@JS('instaStats')
external _InstaStats? get _stats;

/// Visitor statistics (web/analytics.js): which stories are read and shared.
/// Nothing a reader types is ever passed on.
class Analytics {
  Analytics._();

  static void story(NewsCard card) =>
      _stats?.story(card.headline, storyLink(card.id), card.category.name);

  static void share(NewsCard card, String method) =>
      _stats?.event('share', method, card.id);

  static void signedUp(String method) => _stats?.event('sign_up', method, null);
}

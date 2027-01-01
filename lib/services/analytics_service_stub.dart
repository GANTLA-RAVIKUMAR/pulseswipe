import '../models.dart';

/// Visitor statistics exist only in the web app.
class Analytics {
  Analytics._();

  static void story(NewsCard card) {}
  static void share(NewsCard card, String method) {}
  static void signedUp(String method) {}
}

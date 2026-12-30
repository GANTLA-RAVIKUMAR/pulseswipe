import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

class LocationService {
  LocationService._();

  /// Latitude and longitude, or null when refused or unavailable. The
  /// browser asks the reader first; call it from a tap.
  static Future<(double, double)?> current() {
    final result = Completer<(double, double)?>();
    void finish((double, double)? position) {
      if (!result.isCompleted) result.complete(position);
    }

    try {
      web.window.navigator.geolocation.getCurrentPosition(
        (web.GeolocationPosition position) {
          final coords = position.coords;
          finish((coords.latitude, coords.longitude));
        }.toJS,
        (web.GeolocationPositionError error) {
          debugPrint('Location unavailable: ${error.message}');
          finish(null);
        }.toJS,
        web.PositionOptions(
          enableHighAccuracy: false,
          timeout: 12000,
          maximumAge: 600000,
        ),
      );
    } catch (e) {
      debugPrint('Location unavailable: $e');
      finish(null);
    }
    return result.future;
  }
}

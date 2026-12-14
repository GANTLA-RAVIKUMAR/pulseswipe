import 'package:flutter/foundation.dart';

/// Non-web stub: PWA install only exists in the browser.
class InstallService extends ChangeNotifier {
  InstallService._();

  static final InstallService instance = InstallService._();

  bool get canInstall => false;
  bool get isInstalled => false;

  void init() {}

  Future<bool> promptInstall() async => false;
}

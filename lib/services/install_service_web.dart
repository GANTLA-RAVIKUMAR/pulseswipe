import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

extension type _BeforeInstallPromptEvent._(JSObject _) implements JSObject {
  external void prompt();
  external JSPromise<JSObject> get userChoice;
}

/// Browser PWA install flow (beforeinstallprompt).
/// All JS access is guarded by kIsWeb so VM/mobile tests never touch it.
class InstallService extends ChangeNotifier {
  InstallService._();

  static final InstallService instance = InstallService._();

  bool _listening = false;
  bool _installed = false;
  _BeforeInstallPromptEvent? _deferred;

  bool get canInstall => _deferred != null;

  bool get isInstalled {
    if (!kIsWeb) return false;
    if (_installed) return true;
    try {
      return web.window.matchMedia('(display-mode: standalone)').matches;
    } catch (_) {
      return false;
    }
  }

  void init() {
    if (!kIsWeb || _listening) return;
    _listening = true;
    web.window.addEventListener(
      'beforeinstallprompt',
      (web.Event event) {
        event.preventDefault();
        _deferred = _BeforeInstallPromptEvent._(event as JSObject);
        notifyListeners();
      }.toJS,
    );
    web.window.addEventListener(
      'appinstalled',
      (web.Event _) {
        _installed = true;
        _deferred = null;
        notifyListeners();
      }.toJS,
    );
  }

  Future<bool> promptInstall() async {
    final deferred = _deferred;
    if (!kIsWeb || deferred == null) return false;
    deferred.prompt();
    final choice = await deferred.userChoice.toDart;
    _deferred = null;
    notifyListeners();
    return choice.getProperty<JSString>('outcome'.toJS).toDart == 'accepted';
  }
}

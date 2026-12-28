import 'dart:js_interop';

/// [install]: iPhones allow notifications only for the installed app.
enum PushStatus { unsupported, install, denied, off, on }

extension type _InstaPush._(JSObject _) implements JSObject {
  external JSPromise<JSString> status();
  external JSPromise<JSString> enable();
  external JSPromise<JSString> disable();
}

@JS('instaPush')
external _InstaPush? get _push;

/// Phone notifications (web/push.js).
class PushService {
  PushService._();

  static Future<PushStatus> _run(
    JSPromise<JSString> Function(_InstaPush push) call,
  ) async {
    final push = _push;
    if (push == null) return PushStatus.unsupported;
    final name = (await call(push).toDart).toDart;
    return PushStatus.values.asNameMap()[name] ?? PushStatus.unsupported;
  }

  static Future<PushStatus> status() => _run((push) => push.status());

  /// Asks the reader for permission; must be called from a tap.
  static Future<PushStatus> enable() => _run((push) => push.enable());

  static Future<PushStatus> disable() => _run((push) => push.disable());
}

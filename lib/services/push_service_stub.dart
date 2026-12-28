/// Phone notifications exist only in the web app.
enum PushStatus { unsupported, install, denied, off, on }

class PushService {
  PushService._();

  static Future<PushStatus> status() async => PushStatus.unsupported;
  static Future<PushStatus> enable() async => PushStatus.unsupported;
  static Future<PushStatus> disable() async => PushStatus.unsupported;
}

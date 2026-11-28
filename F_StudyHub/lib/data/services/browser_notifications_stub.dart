abstract final class BrowserNotifications {
  static bool get isSupported => false;
  static bool get isGranted => false;
  static Future<bool> requestPermission() async => false;
  static void show(String title, String body) {}
  static void vibrate() {}
  static bool get pageHidden => false;
}

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

abstract final class BrowserNotifications {
  static bool get isSupported => globalContext.has('Notification');

  static bool get isGranted => isSupported && web.Notification.permission == 'granted';

  static Future<bool> requestPermission() async {
    if (!isSupported) return false;
    if (isGranted) return true;
    final result = await web.Notification.requestPermission().toDart;
    return result.toDart == 'granted';
  }

  static void show(String title, String body) {
    if (!isGranted) return;
    web.Notification(title, web.NotificationOptions(body: body, tag: 'studyhub-pomodoro'));
  }

  static void vibrate() {
    try {
      web.window.navigator.vibrate([300, 120, 300].map((e) => e.toJS).toList().toJS);
    } catch (_) {}
  }

  /// La pestaña no está visible: solo entonces vale la pena el aviso.
  static bool get pageHidden => web.document.hidden;
}

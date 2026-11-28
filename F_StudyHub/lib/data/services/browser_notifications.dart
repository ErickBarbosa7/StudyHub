// Avisos y vibración del navegador (spec 004). En móvil/escritorio nativo no
// hacen nada (la vibración nativa usa HapticFeedback).
export 'browser_notifications_stub.dart'
    if (dart.library.js_interop) 'browser_notifications_web.dart';

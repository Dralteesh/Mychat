import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_event_source.dart';

class FcmEventSource implements PushEventSource {
  FcmEventSource([FirebaseMessaging? messaging]) : _fm = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _fm;

  @override
  Stream<Map<String, dynamic>> get onForeground => FirebaseMessaging.onMessage.map((m) => m.data);

  @override
  Stream<Map<String, dynamic>> get onOpened => FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Future<Map<String, dynamic>?> initialMessage() async {
    try {
      return (await _fm.getInitialMessage())?.data;
    } catch (_) {
      return null;
    }
  }
}

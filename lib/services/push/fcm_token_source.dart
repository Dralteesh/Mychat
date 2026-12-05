import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_token_source.dart';

class FcmTokenSource implements PushTokenSource {
  FcmTokenSource([FirebaseMessaging? messaging]) : _fm = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _fm;

  @override
  Future<bool> requestPermission() async {
    try {
      final s = await _fm.requestPermission();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> getToken() async {
    try {
      return await _fm.getToken();
    } catch (_) {
      return null; // بلا Google Play Services أو فشل شبكة: يصل لاحقًا عبر onTokenRefresh
    }
  }

  @override
  Stream<String> get onTokenRefresh => _fm.onTokenRefresh;

  @override
  Future<void> deleteToken() async {
    try {
      await _fm.deleteToken();
    } catch (_) {}
  }
}

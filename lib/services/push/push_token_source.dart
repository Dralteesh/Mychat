/// مصدر رمز الإشعارات (FCM). مفصول ليُختبر المنطق دون Firebase.
abstract class PushTokenSource {
  /// يطلب إذن الإشعارات. false = رُفض (لا نسجّل الجهاز).
  Future<bool> requestPermission();

  /// الرمز الحالي، أو null إن لم يتوفر (أجهزة بلا خدمات Google، أو فشل مؤقت).
  Future<String?> getToken();

  Stream<String> get onTokenRefresh;

  Future<void> deleteToken();
}

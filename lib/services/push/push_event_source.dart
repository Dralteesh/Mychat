/// أحداث الإشعارات الواردة (FCM). مفصول ليُختبر المنطق دون Firebase.
abstract class PushEventSource {
  /// بيانات إشعار وصل والتطبيق مفتوح.
  Stream<Map<String, dynamic>> get onForeground;

  /// بيانات إشعار ضغط عليه المستخدم والتطبيق في الخلفية.
  Stream<Map<String, dynamic>> get onOpened;

  /// بيانات الإشعار الذي فتح التطبيق وهو مغلق (إن وُجد).
  Future<Map<String, dynamic>?> initialMessage();
}

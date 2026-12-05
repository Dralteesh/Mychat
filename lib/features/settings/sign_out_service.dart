/// تسجيل الخروج: يلغي تسجيل الجهاز للإشعارات ثم يخرج من الحساب.
///
/// الترتيب مهم: حذف مستند الجهاز في Firestore يحتاج جلسة صالحة، فيسبق الخروج.
/// فشل إلغاء التسجيل لا يمنع الخروج (رمز ميّت تحذفه الدالة السحابية لاحقًا).
/// البيانات المحلية (قاعدة البيانات والمفاتيح) لا تُمسح.
class SignOutService {
  SignOutService({required Future<void> Function() unregisterDevice, required Future<void> Function() signOut})
      : _unregisterDevice = unregisterDevice,
        _signOut = signOut;

  final Future<void> Function() _unregisterDevice;
  final Future<void> Function() _signOut;

  Future<void> signOut() async {
    try {
      await _unregisterDevice();
    } catch (_) {
      // نتابع الخروج.
    }
    await _signOut();
  }
}

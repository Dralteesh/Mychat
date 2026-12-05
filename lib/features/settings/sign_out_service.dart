/// تسجيل الخروج: يلغي تسجيل الجهاز للإشعارات ثم يخرج من الحساب، واختياريًا يمسح بيانات الجهاز.
///
/// الترتيب مهم: حذف مستند الجهاز في Firestore يحتاج جلسة صالحة، فيسبق الخروج؛
/// والمسح يأتي بعد الخروج كي لا تتفاعل خدمات المزامنة وهي تعمل مع بيانات تُحذف.
/// فشل إلغاء التسجيل لا يمنع الخروج (رمز ميّت تحذفه الدالة السحابية لاحقًا).
/// دون [wipe] لا تُمسح البيانات المحلية (قاعدة البيانات والمفاتيح).
class SignOutService {
  SignOutService({
    required Future<void> Function() unregisterDevice,
    required Future<void> Function() signOut,
    Future<void> Function()? wipeLocalData,
  })  : _unregisterDevice = unregisterDevice,
        _signOut = signOut,
        _wipeLocalData = wipeLocalData;

  final Future<void> Function() _unregisterDevice;
  final Future<void> Function() _signOut;
  final Future<void> Function()? _wipeLocalData;

  Future<void> signOut({bool wipe = false}) async {
    try {
      await _unregisterDevice();
    } catch (_) {
      // نتابع الخروج.
    }
    await _signOut();
    if (wipe) await _wipeLocalData?.call();
  }
}

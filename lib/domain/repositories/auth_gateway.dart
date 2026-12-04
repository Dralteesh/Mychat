enum AuthFailureCode {
  invalidPhone,
  invalidCode,
  codeExpired,
  tooManyRequests,
  network,
  unavailable,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.code);
  final AuthFailureCode code;

  @override
  String toString() => 'AuthFailure($code)';
}

/// نتيجة طلب إرسال الرمز.
sealed class PhoneCodeResult {
  const PhoneCodeResult();
}

/// أُرسل الرمز؛ يجب على المستخدم إدخاله.
class CodeSent extends PhoneCodeResult {
  const CodeSent(this.verificationId);
  final String verificationId;
}

/// تحقّق تلقائي (أندرويد): سُجّل الدخول دون إدخال الرمز.
class AutoVerified extends PhoneCodeResult {
  const AutoVerified();
}

/// واجهة المصادقة بالهاتف. التنفيذ الحقيقي عبر Firebase في طبقة data.
abstract class AuthGateway {
  /// يُصدر uid الحالي (أو null عند عدم تسجيل الدخول)، ويُصدر عند كل تغيّر.
  Stream<String?> uidChanges();

  String? get currentUid;

  /// رقم المستخدم الحالي بصيغة E.164.
  String? get currentPhone;

  Future<PhoneCodeResult> sendCode(String phoneE164);

  Future<void> confirmCode({required String verificationId, required String code});

  Future<void> signOut();
}

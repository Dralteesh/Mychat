import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/repositories/auth_gateway.dart';
import 'package:mychat/features/auth/login_controller.dart';

class _FakeAuth implements AuthGateway {
  PhoneCodeResult sendResult = const CodeSent('vid-1');
  Object? sendError;
  Object? confirmError;
  final sent = <String>[];
  final confirmed = <String>[];

  @override
  Future<PhoneCodeResult> sendCode(String phoneE164) async {
    sent.add(phoneE164);
    if (sendError != null) throw sendError!;
    return sendResult;
  }

  @override
  Future<void> confirmCode({required String verificationId, required String code}) async {
    if (confirmError != null) throw confirmError!;
    confirmed.add('$verificationId:$code');
  }

  @override
  Stream<String?> uidChanges() => const Stream.empty();
  @override
  String? get currentUid => null;
  @override
  String? get currentPhone => null;
  @override
  Future<void> signOut() async {}
}

void main() {
  late _FakeAuth auth;
  late DateTime clock;
  late LoginController c;

  setUp(() {
    auth = _FakeAuth();
    clock = DateTime(2026, 1, 1, 12);
    c = LoginController(auth, now: () => clock, resendCooldown: const Duration(seconds: 60));
  });

  test('رقم غير صالح: خطأ بلا استدعاء للشبكة', () async {
    await c.submitPhone('0501234567');
    expect(c.state.error, AuthFailureCode.invalidPhone);
    expect(auth.sent, isEmpty);
  });

  test('رقم صالح: ينتقل لخطوة الرمز ويرسل الرقم مُطبَّعًا', () async {
    await c.submitPhone('+966 50 123 4567');
    expect(auth.sent, ['+966501234567']);
    expect(c.state.step, LoginStep.code);
    expect(c.state.verificationId, 'vid-1');
    expect(c.state.busy, isFalse);
    expect(c.state.error, isNull);
  });

  test('فشل الإرسال يعرض رمز الخطأ ويبقى في خطوة الرقم', () async {
    auth.sendError = const AuthFailure(AuthFailureCode.tooManyRequests);
    await c.submitPhone('+966501234567');
    expect(c.state.error, AuthFailureCode.tooManyRequests);
    expect(c.state.step, LoginStep.phone);
    expect(c.state.busy, isFalse);
  });

  test('استثناء غير متوقع يصبح unknown', () async {
    auth.sendError = StateError('x');
    await c.submitPhone('+966501234567');
    expect(c.state.error, AuthFailureCode.unknown);
  });

  test('التحقق التلقائي لا ينقل لخطوة الرمز', () async {
    auth.sendResult = const AutoVerified();
    await c.submitPhone('+966501234567');
    expect(c.state.step, LoginStep.phone);
    expect(c.state.busy, isFalse);
  });

  test('رمز بصيغة خاطئة يُرفض محليًا', () async {
    await c.submitPhone('+966501234567');
    await c.submitCode('123');
    expect(c.state.error, AuthFailureCode.invalidCode);
    expect(auth.confirmed, isEmpty);
  });

  test('رمز صحيح (بأرقام عربية) يُرسل مُطبَّعًا', () async {
    await c.submitPhone('+966501234567');
    await c.submitCode('١٢٣٤٥٦');
    expect(auth.confirmed, ['vid-1:123456']);
    expect(c.state.error, isNull);
  });

  test('رمز خاطئ من الخادم يعرض invalidCode', () async {
    await c.submitPhone('+966501234567');
    auth.confirmError = const AuthFailure(AuthFailureCode.invalidCode);
    await c.submitCode('123456');
    expect(c.state.error, AuthFailureCode.invalidCode);
    expect(c.state.busy, isFalse);
  });

  test('إعادة الإرسال ممنوعة قبل انتهاء المهلة ومسموحة بعدها', () async {
    await c.submitPhone('+966501234567');
    expect(c.canResend, isFalse);
    await c.resend();
    expect(auth.sent.length, 1);

    clock = clock.add(const Duration(seconds: 61));
    expect(c.canResend, isTrue);
    await c.resend();
    expect(auth.sent.length, 2);
    expect(c.canResend, isFalse); // مهلة جديدة
  });

  test('تغيير الرقم يعود لخطوة الإدخال', () async {
    await c.submitPhone('+966501234567');
    c.editPhone();
    expect(c.state.step, LoginStep.phone);
    expect(c.state.verificationId, isNull);
  });
}

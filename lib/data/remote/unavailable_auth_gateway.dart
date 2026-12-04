import '../../domain/repositories/auth_gateway.dart';

/// يُستخدم عند غياب إعداد Firebase (وضع محلي فقط).
class UnavailableAuthGateway implements AuthGateway {
  const UnavailableAuthGateway();

  @override
  Stream<String?> uidChanges() => Stream<String?>.value(null);

  @override
  String? get currentUid => null;

  @override
  String? get currentPhone => null;

  @override
  Future<PhoneCodeResult> sendCode(String phoneE164) => throw const AuthFailure(AuthFailureCode.unavailable);

  @override
  Future<void> confirmCode({required String verificationId, required String code}) =>
      throw const AuthFailure(AuthFailureCode.unavailable);

  @override
  Future<void> signOut() async {}
}

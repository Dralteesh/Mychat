import '../entities/device_registration.dart';

/// تسجيل أجهزة المستخدم في السحابة (users/{uid}/devices/{id}).
abstract class DeviceGateway {
  /// ينشئ المستند أو يحدّث الرمز (idempotent).
  Future<void> upsert(String uid, DeviceRegistration device);

  Future<void> delete(String uid, String deviceId);
}

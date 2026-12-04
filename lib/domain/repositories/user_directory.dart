import '../entities/user.dart';

/// دليل المستخدمين البعيد. يرمي عند فشل الشبكة، ويعيد null إن لم يوجد المستخدم.
abstract class UserDirectory {
  Future<AppUser?> fetch(String uid);

  /// [phoneE164] بصيغة +966...
  Future<AppUser?> findByPhone(String phoneE164);
}

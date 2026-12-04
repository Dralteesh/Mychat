import '../entities/user.dart';

abstract class ProfileRepository {
  /// null إن لم يكن للمستخدم ملف بعد.
  Future<AppUser?> fetch(String uid);

  /// يحفظ الملف (دمجًا). [isNew] يضيف createdAt مرة واحدة فقط.
  Future<void> save(AppUser user, {required bool isNew});
}

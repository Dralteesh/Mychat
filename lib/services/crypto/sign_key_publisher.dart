import '../../domain/repositories/profile_repository.dart';
import 'signing_key_service.dart';

/// ينشر مفتاح التحقق العام في `users/{uid}` إن لم يكن منشورًا أو تغيّر (مثل إعادة التثبيت).
/// لا يعمل قبل وجود الملف الشخصي.
class SignKeyPublisher {
  SignKeyPublisher({required this.uid, required SigningKeyService keys, required ProfileRepository profiles})
      : _keys = keys,
        _profiles = profiles;

  final String uid;
  final SigningKeyService _keys;
  final ProfileRepository _profiles;

  /// true إن كان المفتاح المنشور يطابق المحلي بعد الاستدعاء. false عند أي فشل (يُعاد المحاولة لاحقًا).
  Future<bool> publishIfNeeded() async {
    try {
      final local = await _keys.ensurePublicKey();
      final profile = await _profiles.fetch(uid);
      if (profile == null) return false;
      if (profile.signPublicKey == local) return true;
      await _profiles.updateSignPublicKey(uid, local);
      return true;
    } catch (_) {
      return false;
    }
  }
}

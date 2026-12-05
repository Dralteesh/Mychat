import 'dart:typed_data';

/// تخزين دائم لمفاتيح التحقق من التوقيع، ليعمل التحقق بلا إنترنت بعد إعادة تشغيل التطبيق.
abstract class SignKeyCache {
  Future<Uint8List?> read(String uid);
  Future<void> write(String uid, Uint8List key);
}

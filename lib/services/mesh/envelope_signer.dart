import 'dart:typed_data';

/// توقيع الظروف والتحقق منها (يمنع تلاعب الوسطاء).
///
/// ملاحظة دمج: مفتاح الهوية الحالي X25519 (crypto_box) ولا يصلح للتوقيع.
/// التنفيذ الحقيقي يحتاج مفتاح Ed25519 (libsodium `crypto.sign`) يُنشر مع `publicKey`
/// في `users/{uid}`؛ يُضاف عند دمج المرحلة 6.
abstract class EnvelopeSigner {
  /// توقيع (base64) للبايتات بمفتاح هذا الجهاز.
  Future<String> sign(Uint8List data);

  /// يتحقق من توقيع [signerUid]. false عند الفشل أو إن لم يُعرف مفتاحه.
  Future<bool> verify({required String signerUid, required Uint8List data, required String signature});
}

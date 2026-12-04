import 'dart:typed_data';

/// الملف غير موجود في التخزين السحابي (دائم، لا فائدة من إعادة المحاولة).
class BlobNotFound implements Exception {
  const BlobNotFound();
}

/// تخزين الملفات المشفّرة السحابي (Firebase Storage). المحتوى مشفّر قبل الوصول إليه.
abstract class BlobStorage {
  /// يرفع [bytes] إلى [path]. يرمي عند أي فشل (مؤقت ما لم يُذكر خلاف ذلك).
  Future<void> upload(String path, Uint8List bytes);

  /// يرمي [BlobNotFound] إن لم يوجد، وغيره عند فشل الشبكة.
  Future<Uint8List> download(String path);
}

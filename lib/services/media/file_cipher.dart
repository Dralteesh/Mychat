import 'dart:typed_data';

class EncryptedFile {
  const EncryptedFile({required this.bytes, required this.key});

  /// nonce + ciphertext (جاهز للرفع).
  final Uint8List bytes;

  /// base64: مفتاح فك التشفير، يُرسل داخل الرسالة المشفّرة فقط.
  final String key;
}

/// تشفير الملفات بمفتاح عشوائي لكل ملف. التنفيذ الحقيقي: SodiumFileCipher.
abstract class FileCipher {
  Future<EncryptedFile> encrypt(Uint8List plain);

  /// يرمي إن كان المفتاح خاطئًا أو الملف معدّلًا.
  Future<Uint8List> decrypt(Uint8List encrypted, {required String key});
}

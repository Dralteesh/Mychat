import '../../domain/entities/attachment.dart';
import '../../domain/media_rules.dart';
import 'blob_storage.dart';
import 'file_cipher.dart';
import 'local_files.dart';

/// المرفق لا يمكن رفعه أبدًا (الملف مفقود/كبير). الرسالة تصبح failed.
class AttachmentUnavailable implements Exception {
  const AttachmentUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'AttachmentUnavailable($reason)';
}

/// يشفّر الملف المحلي ويرفعه، ويعيد المرفق بمساره البعيد ومفتاحه.
/// أي استثناء آخر غير [AttachmentUnavailable] مؤقت (شبكة) وتُعاد المحاولة لاحقًا.
class AttachmentUploader {
  AttachmentUploader({
    required FileCipher cipher,
    required BlobStorage blobs,
    required LocalFiles files,
    required this.pathFor,
  })  : _cipher = cipher,
        _blobs = blobs,
        _files = files;

  final FileCipher _cipher;
  final BlobStorage _blobs;
  final LocalFiles _files;

  /// مسار التخزين البعيد للمرفق.
  final String Function(String conversationId, String messageId, String attachmentId) pathFor;

  Future<Attachment> upload(Attachment a, {required String conversationId}) async {
    if (a.remoteUrl != null && a.fileKey != null) return a; // رُفع سابقًا
    final local = a.localPath;
    if (local == null || !await _files.exists(local)) {
      throw const AttachmentUnavailable('الملف المحلي غير موجود');
    }
    if (await _files.length(local) > MediaRules.maxBytes) {
      throw const AttachmentUnavailable('الملف أكبر من الحد المسموح');
    }
    final plain = await _files.read(local);
    final enc = await _cipher.encrypt(plain);
    final path = pathFor(conversationId, a.messageId, a.id);
    await _blobs.upload(path, enc.bytes);
    return a.copyWith(remoteUrl: path, fileKey: enc.key);
  }
}

import 'dart:async';

import '../../domain/entities/attachment.dart';
import '../../domain/media_rules.dart';
import '../../domain/repositories/chat_local_store.dart';
import 'blob_storage.dart';
import 'file_cipher.dart';
import 'local_files.dart';

/// تعذّر التنزيل نهائيًا (الملف محذوف أو المفتاح لا يفك التشفير).
class MediaUnavailable implements Exception {
  const MediaUnavailable();
}

/// ينزّل مرفقًا واردًا عند الحاجة، يفك تشفيره، ويحفظه محليًا (مرة واحدة حتى لو طُلب معًا).
class MediaDownloader {
  MediaDownloader({
    required ChatLocalStore store,
    required BlobStorage blobs,
    required FileCipher cipher,
    required LocalFiles files,
  })  : _store = store,
        _blobs = blobs,
        _cipher = cipher,
        _files = files;

  final ChatLocalStore _store;
  final BlobStorage _blobs;
  final FileCipher _cipher;
  final LocalFiles _files;
  final _inFlight = <String, Future<String>>{};

  /// يعيد المسار المحلي (موجودًا أو بعد التنزيل). يرمي [MediaUnavailable] أو خطأ شبكة مؤقتًا.
  Future<String> ensureLocal(Attachment a) {
    // الكتلة {} مقصودة: إعادة Future من whenComplete تجعله ينتظر نفسه فيتعلّق للأبد.
    return _inFlight[a.id] ??= _run(a).whenComplete(() {
      _inFlight.remove(a.id);
    });
  }

  Future<String> _run(Attachment a) async {
    final local = a.localPath;
    if (local != null && await _files.exists(local)) return local;

    final remote = a.remoteUrl;
    final key = a.fileKey;
    if (remote == null || key == null) throw const MediaUnavailable();

    try {
      final encrypted = await _blobs.download(remote);
      final plain = await _cipher.decrypt(encrypted, key: key);
      final ext = a.fileName != null ? MediaRules.extensionOf(a.fileName!) : MediaRules.extensionFromMime(a.mimeType ?? '');
      final base = a.fileName != null ? MediaRules.safeFileName(a.fileName!) : (ext.isEmpty ? a.id : '${a.id}.$ext');
      final path = await _files.save(base, plain);
      await _store.updateAttachment(a.id, localPath: path);
      return path;
    } on BlobNotFound {
      throw const MediaUnavailable();
    } on FormatException {
      throw const MediaUnavailable();
    }
  }
}

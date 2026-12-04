import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

import '../../domain/media_rules.dart';
import '../../services/media/blob_storage.dart';

class FirebaseBlobStorage implements BlobStorage {
  FirebaseBlobStorage([FirebaseStorage? storage]) : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  /// تقدير الحد الأعلى مع نفقات التشفير (nonce + MAC).
  static const _maxDownload = MediaRules.maxBytes + 1024;

  /// الرفع يُترك للـSDK طالما يتقدّم؛ المهلة الكلية تمنع التعليق بلا نهاية دون اتصال.
  static const _uploadTimeout = Duration(minutes: 5);

  @override
  Future<void> upload(String path, Uint8List bytes) async {
    await _storage
        .ref(path)
        .putData(bytes, SettableMetadata(contentType: 'application/octet-stream'))
        .timeout(_uploadTimeout);
  }

  @override
  Future<Uint8List> download(String path) async {
    try {
      final data = await _storage.ref(path).getData(_maxDownload).timeout(_uploadTimeout);
      if (data == null) throw const BlobNotFound();
      return data;
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') throw const BlobNotFound();
      rethrow;
    }
  }
}

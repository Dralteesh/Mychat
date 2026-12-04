import 'dart:convert';
import 'dart:typed_data';

import 'package:sodium_libs/sodium_libs.dart';

import 'file_cipher.dart';

/// crypto_secretbox (XSalsa20-Poly1305) بمفتاح عشوائي لكل ملف. الصيغة: nonce ثم النص المشفّر.
class SodiumFileCipher implements FileCipher {
  static Future<Sodium>? _sodium;

  Future<Sodium> get _s => _sodium ??= SodiumInit.init();

  @override
  Future<EncryptedFile> encrypt(Uint8List plain) async {
    final sodium = await _s;
    final box = sodium.crypto.secretBox;
    final key = box.keygen();
    try {
      final nonce = sodium.randombytes.buf(box.nonceBytes);
      final cipher = box.easy(message: plain, nonce: nonce, key: key);
      final out = Uint8List(nonce.length + cipher.length)
        ..setRange(0, nonce.length, nonce)
        ..setRange(nonce.length, nonce.length + cipher.length, cipher);
      return EncryptedFile(bytes: out, key: base64Encode(key.extractBytes()));
    } finally {
      key.dispose();
    }
  }

  @override
  Future<Uint8List> decrypt(Uint8List encrypted, {required String key}) async {
    final sodium = await _s;
    final box = sodium.crypto.secretBox;
    if (encrypted.length <= box.nonceBytes) throw const FormatException('ملف مشفّر قصير');
    final secret = sodium.secureCopy(base64Decode(key));
    try {
      return box.openEasy(
        cipherText: Uint8List.sublistView(encrypted, box.nonceBytes),
        nonce: Uint8List.sublistView(encrypted, 0, box.nonceBytes),
        key: secret,
      );
    } on SodiumException {
      throw const FormatException('فشل فك تشفير الملف');
    } finally {
      secret.dispose();
    }
  }
}

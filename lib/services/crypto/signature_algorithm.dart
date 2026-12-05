import 'dart:typed_data';

import 'package:sodium_libs/sodium_libs.dart';

import 'key_pair_generator.dart' show RawKeyPair;

/// خوارزمية توقيع رقمي. مفصولة عن libsodium ليسهل اختبار المنطق فوقها.
abstract class SignatureAlgorithm {
  Future<RawKeyPair> generateKeyPair();

  /// توقيع مفصول (detached) بالمفتاح الخاص.
  Future<Uint8List> sign(Uint8List data, Uint8List secretKey);

  /// false لأي فشل، بما فيه أطوال خاطئة للمفتاح أو التوقيع (لا يرمي).
  Future<bool> verify(Uint8List data, Uint8List signature, Uint8List publicKey);
}

/// Ed25519 عبر libsodium (`crypto_sign_detached`).
class SodiumEd25519 implements SignatureAlgorithm {
  static const publicKeyLength = 32;
  static const secretKeyLength = 64;
  static const signatureLength = 64;

  static Future<Sodium>? _sodium;
  Future<Sodium> get _s => _sodium ??= SodiumInit.init();

  @override
  Future<RawKeyPair> generateKeyPair() async {
    final sodium = await _s;
    final pair = sodium.crypto.sign.keyPair();
    try {
      return RawKeyPair(
        publicKey: Uint8List.fromList(pair.publicKey),
        secretKey: pair.secretKey.extractBytes(),
      );
    } finally {
      pair.secretKey.dispose();
    }
  }

  @override
  Future<Uint8List> sign(Uint8List data, Uint8List secretKey) async {
    final sodium = await _s;
    final key = sodium.secureCopy(secretKey);
    try {
      return sodium.crypto.sign.detached(message: data, secretKey: key);
    } finally {
      key.dispose();
    }
  }

  @override
  Future<bool> verify(Uint8List data, Uint8List signature, Uint8List publicKey) async {
    if (signature.length != signatureLength || publicKey.length != publicKeyLength) return false;
    try {
      final sodium = await _s;
      return sodium.crypto.sign.verifyDetached(message: data, signature: signature, publicKey: publicKey);
    } catch (_) {
      return false;
    }
  }
}

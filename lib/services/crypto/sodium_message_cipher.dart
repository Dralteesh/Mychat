import 'dart:convert';
import 'dart:typed_data';

import 'package:sodium_libs/sodium_libs.dart';

import 'identity_key_service.dart';
import 'message_cipher.dart';

/// crypto_box (X25519 + XSalsa20-Poly1305) بين مفتاحي الهوية. nonce عشوائي لكل رسالة.
class SodiumMessageCipher implements MessageCipher {
  SodiumMessageCipher(this._keys);

  final IdentityKeyService _keys;
  static Future<Sodium>? _sodium;

  Future<Sodium> get _s => _sodium ??= SodiumInit.init();

  Future<SecureKey> _mySecret(Sodium sodium) async {
    final raw = await _keys.readSecretKey();
    if (raw == null) throw StateError('المفتاح الخاص غير موجود');
    return sodium.secureCopy(raw);
  }

  @override
  Future<EncryptedPayload> encrypt({required String plaintext, required String recipientPublicKey}) async {
    final sodium = await _s;
    final secret = await _mySecret(sodium);
    try {
      final nonce = sodium.randombytes.buf(sodium.crypto.box.nonceBytes);
      final cipher = sodium.crypto.box.easy(
        message: Uint8List.fromList(utf8.encode(plaintext)),
        nonce: nonce,
        publicKey: base64Decode(recipientPublicKey),
        secretKey: secret,
      );
      return EncryptedPayload(ciphertext: base64Encode(cipher), nonce: base64Encode(nonce));
    } finally {
      secret.dispose();
    }
  }

  @override
  Future<String> decrypt({required EncryptedPayload payload, required String senderPublicKey}) async {
    final sodium = await _s;
    final secret = await _mySecret(sodium);
    try {
      final plain = sodium.crypto.box.openEasy(
        cipherText: base64Decode(payload.ciphertext),
        nonce: base64Decode(payload.nonce),
        publicKey: base64Decode(senderPublicKey),
        secretKey: secret,
      );
      return utf8.decode(plain);
    } finally {
      secret.dispose();
    }
  }
}

import 'dart:typed_data';

import 'package:sodium_libs/sodium_libs.dart';

class RawKeyPair {
  const RawKeyPair({required this.publicKey, required this.secretKey});
  final Uint8List publicKey;
  final Uint8List secretKey;
}

abstract class KeyPairGenerator {
  Future<RawKeyPair> generate();
}

/// مفتاح هوية X25519 (crypto_box) عبر libsodium.
class SodiumKeyPairGenerator implements KeyPairGenerator {
  @override
  Future<RawKeyPair> generate() async {
    final sodium = await SodiumInit.init();
    final pair = sodium.crypto.box.keyPair();
    try {
      return RawKeyPair(
        publicKey: Uint8List.fromList(pair.publicKey),
        secretKey: pair.secretKey.extractBytes(),
      );
    } finally {
      pair.secretKey.dispose();
    }
  }
}

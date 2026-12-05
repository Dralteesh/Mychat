import 'dart:typed_data';

import 'package:mychat/services/crypto/key_pair_generator.dart';
import 'package:mychat/services/crypto/key_value_store.dart';
import 'package:mychat/services/crypto/signature_algorithm.dart';

/// خوارزمية وهمية حتمية: التوقيع = المفتاح العام (32) + بصمة البيانات (4).
/// تكشف تغيّر البيانات أو اختلاف المفتاح، دون حاجة لمكتبة libsodium الأصلية.
class FakeSignatureAlgorithm implements SignatureAlgorithm {
  int generated = 0;

  static Uint8List _pubOf(Uint8List sk) => Uint8List.fromList(sk.take(32).map((b) => (b + 100) & 0xFF).toList());

  static Uint8List _hash(Uint8List data) {
    var h = 7;
    for (final b in data) {
      h = (h * 31 + b) & 0xFFFFFFFF;
    }
    return Uint8List.fromList([h >> 24, (h >> 16) & 0xFF, (h >> 8) & 0xFF, h & 0xFF]);
  }

  static bool _eq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Future<RawKeyPair> generateKeyPair() async {
    generated++;
    final sk = Uint8List.fromList(List.filled(64, generated));
    return RawKeyPair(publicKey: _pubOf(sk), secretKey: sk);
  }

  @override
  Future<Uint8List> sign(Uint8List data, Uint8List secretKey) async =>
      Uint8List.fromList([..._pubOf(secretKey), ..._hash(data)]);

  @override
  Future<bool> verify(Uint8List data, Uint8List signature, Uint8List publicKey) async {
    if (signature.length != 36) return false;
    return _eq(signature.sublist(0, 32), publicKey) && _eq(signature.sublist(32), _hash(data));
  }
}

class MemKeyStore implements KeyValueStore {
  final map = <String, String>{};
  bool failReads = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('تالف');
    return map[key];
  }

  @override
  Future<void> write(String key, String value) async => map[key] = value;

  @override
  Future<void> delete(String key) async => map.remove(key);
}

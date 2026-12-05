import 'dart:convert';
import 'dart:typed_data';

import 'key_value_store.dart';
import 'signature_algorithm.dart';

/// مفتاح التوقيع Ed25519 لهذا الجهاز (منفصل عن مفتاح الهوية X25519 الخاص بالتشفير).
/// يُولَّد مرة واحدة ويُحفظ في التخزين الآمن؛ العام فقط يُنشر في `users/{uid}.signPublicKey`.
class SigningKeyService {
  SigningKeyService(this._algorithm, this._store);

  final SignatureAlgorithm _algorithm;
  final KeyValueStore _store;

  static const publicKeyKey = 'signing.publicKey';
  static const secretKeyKey = 'signing.secretKey';

  Future<String>? _inflight;

  /// المفتاح العام (base64)، ويولّد الزوج إن لم يوجد.
  Future<String> ensurePublicKey() => _inflight ??= _ensure().whenComplete(() => _inflight = null);

  Future<String> _ensure() async {
    final pub = await _safeRead(publicKeyKey);
    final sec = await _safeRead(secretKeyKey);
    if (pub != null && sec != null) return pub;

    final pair = await _algorithm.generateKeyPair();
    final pubB64 = base64Encode(pair.publicKey);
    // الخاص أولًا: لو انقطعت العملية بينهما يُعاد التوليد بدل أن يبقى عام بلا خاص.
    await _store.write(secretKeyKey, base64Encode(pair.secretKey));
    await _store.write(publicKeyKey, pubB64);
    return pubB64;
  }

  /// null إن لم يوجد أو كانت القراءة تالفة.
  Future<Uint8List?> readSecretKey() async {
    final s = await _safeRead(secretKeyKey);
    if (s == null) return null;
    try {
      return base64Decode(s);
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    await _store.delete(secretKeyKey);
    await _store.delete(publicKeyKey);
  }

  /// قراءة تالفة (مثل استعادة نسخة احتياطية بلا مفاتيح Keystore) تُعامل كغياب.
  Future<String?> _safeRead(String key) async {
    try {
      return await _store.read(key);
    } catch (_) {
      return null;
    }
  }
}

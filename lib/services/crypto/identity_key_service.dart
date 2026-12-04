import 'dart:convert';
import 'dart:typed_data';

import 'key_pair_generator.dart';
import 'key_value_store.dart';

/// يولّد مفتاح الهوية مرة واحدة ويحفظه في التخزين الآمن.
/// المفتاح الخاص لا يغادر الجهاز؛ العام فقط يُنشر في Firestore.
class IdentityKeyService {
  IdentityKeyService(this._generator, this._store);

  final KeyPairGenerator _generator;
  final KeyValueStore _store;

  static const publicKeyKey = 'identity.publicKey';
  static const secretKeyKey = 'identity.secretKey';

  Future<String>? _inflight;

  /// يعيد المفتاح العام (base64)، ويولّد الزوج إن لم يوجد.
  Future<String> ensurePublicKey() => _inflight ??= _ensure().whenComplete(() => _inflight = null);

  Future<String> _ensure() async {
    final pub = await _safeRead(publicKeyKey);
    final sec = await _safeRead(secretKeyKey);
    if (pub != null && sec != null) return pub;

    final pair = await _generator.generate();
    final pubB64 = base64Encode(pair.publicKey);
    // الخاص أولًا: لو انقطعت العملية بينهما يُعاد التوليد بدل أن يبقى عام بلا خاص.
    await _store.write(secretKeyKey, base64Encode(pair.secretKey));
    await _store.write(publicKeyKey, pubB64);
    return pubB64;
  }

  /// للمراحل اللاحقة (فك التشفير). null إن لم يوجد.
  Future<Uint8List?> readSecretKey() async {
    final s = await _safeRead(secretKeyKey);
    return s == null ? null : base64Decode(s);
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

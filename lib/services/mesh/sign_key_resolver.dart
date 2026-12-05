import 'dart:convert';
import 'dart:typed_data';

import '../../domain/repositories/user_directory.dart';
import 'sign_key_cache.dart';

/// يجلب مفتاح التحقق (Ed25519) لمستخدم من الدليل، مع تخزين مؤقت في الذاكرة.
/// عند فشل الشبكة يُستخدم آخر مفتاح معروف (حتى لو انتهت مدته، وحتى من التخزين الدائم
/// [persistent] بعد إعادة التشغيل) لأن الـMesh يعمل بلا إنترنت.
class SignKeyResolver {
  SignKeyResolver(this._directory,
      {this.persistent, DateTime Function()? now, this.ttl = const Duration(minutes: 15)})
      : _now = now ?? DateTime.now;

  final UserDirectory _directory;
  final SignKeyCache? persistent;
  final DateTime Function() _now;
  final Duration ttl;
  final _cache = <String, ({Uint8List key, DateTime at})>{};

  /// null إن لم يُعرف مفتاح [uid] (غير موجود، أو بلا مفتاح توقيع، أو تالف، أو فشل الجلب بلا نسخة محفوظة).
  Future<Uint8List?> resolve(String uid) async {
    final cached = _cache[uid];
    if (cached != null && _now().difference(cached.at) < ttl) return cached.key;

    final String b64;
    try {
      final user = await _directory.fetch(uid);
      if (user == null) return null;
      b64 = user.signPublicKey;
    } catch (_) {
      return cached?.key ?? await _readPersistent(uid);
    }
    if (b64.isEmpty) return null;

    final Uint8List key;
    try {
      key = base64Decode(b64);
    } catch (_) {
      return null;
    }
    _cache[uid] = (key: key, at: _now());
    try {
      await persistent?.write(uid, key);
    } catch (_) {
      // فشل الحفظ لا يمنع استعمال المفتاح الآن.
    }
    return key;
  }

  Future<Uint8List?> _readPersistent(String uid) async {
    try {
      return await persistent?.read(uid);
    } catch (_) {
      return null;
    }
  }
}

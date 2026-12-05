import 'dart:math';

import '../crypto/key_value_store.dart';

/// تعذّرت قراءة مفتاح تشفير القاعدة من التخزين الآمن.
/// لا نولّد مفتاحًا جديدًا في هذه الحالة: ذلك يجعل القاعدة المشفّرة الموجودة غير قابلة للفتح.
class DbKeyUnavailable implements Exception {
  const DbKeyUnavailable(this.cause);
  final Object cause;
  @override
  String toString() => 'DbKeyUnavailable: $cause';
}

/// يولّد مفتاح SQLCipher (256 بت) مرة واحدة ويحفظه في التخزين الآمن.
class DbKeyService {
  DbKeyService(this._store, {Random? random}) : _random = random ?? Random.secure();

  final KeyValueStore _store;
  final Random _random;

  static const storageKey = 'db.encryptionKey';
  static const keyBytes = 32;

  Future<String>? _inflight;

  /// المفتاح بصيغة hex (64 خانة). يولّده إن لم يوجد.
  Future<String> ensureKey() => _inflight ??= _ensure().whenComplete(() => _inflight = null);

  /// هل يوجد مفتاح محفوظ؟ (دون توليد)
  Future<bool> hasKey() async => (await _read()) != null;

  /// يحذف المفتاح (عند مسح بيانات الجهاز). القاعدة المشفّرة تصبح غير قابلة للفتح.
  Future<void> deleteKey() => _store.delete(storageKey);

  Future<String> _ensure() async {
    final existing = await _read();
    if (existing != null) return existing;
    final key = _generate();
    await _store.write(storageKey, key);
    return key;
  }

  Future<String?> _read() async {
    try {
      final v = await _store.read(storageKey);
      return (v == null || !_isValid(v)) ? null : v;
    } catch (e) {
      throw DbKeyUnavailable(e);
    }
  }

  String _generate() {
    final b = List<int>.generate(keyBytes, (_) => _random.nextInt(256));
    return b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _isValid(String v) => RegExp(r'^[0-9a-f]{64}$').hasMatch(v);
}

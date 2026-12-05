import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../../services/mesh/sign_key_cache.dart';
import 'database.dart';

/// جدول `peer_sign_keys`: آخر مفتاح تحقق معروف لكل مستخدم.
class DriftSignKeyCache implements SignKeyCache {
  DriftSignKeyCache(this._db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  @override
  Future<Uint8List?> read(String uid) async {
    final row = await (_db.select(_db.peerSignKeysTable)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    if (row == null) return null;
    try {
      return base64Decode(row.signKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String uid, Uint8List key) {
    return _db.into(_db.peerSignKeysTable).insertOnConflictUpdate(
          PeerSignKeysTableCompanion.insert(uid: uid, signKey: base64Encode(key), updatedAt: _now().millisecondsSinceEpoch),
        );
  }
}

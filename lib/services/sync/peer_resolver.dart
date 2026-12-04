import '../../domain/entities/user.dart';
import '../../domain/repositories/chat_local_store.dart';
import '../../domain/repositories/user_directory.dart';

/// يجلب ملف مستخدم (ومفتاحه العام): من الكاش المحلي أولًا ثم من الدليل.
/// يرمي عند فشل الشبكة (لا يُخلط مع "غير موجود" = null).
class PeerResolver {
  PeerResolver(this._store, this._directory);

  final ChatLocalStore _store;
  final UserDirectory _directory;

  /// [refresh] يتجاوز الكاش (مثلًا بعد فشل فك التشفير لأن المفتاح تغيّر).
  Future<AppUser?> resolve(String uid, {bool refresh = false}) async {
    if (!refresh) {
      final cached = await _store.getUser(uid);
      if (cached != null && cached.publicKey.isNotEmpty) return cached;
    }
    final remote = await _directory.fetch(uid);
    if (remote != null) {
      await _store.upsertUser(remote);
      return remote;
    }
    return _store.getUser(uid);
  }
}

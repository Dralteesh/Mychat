import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/user.dart';
import '../../domain/repositories/user_directory.dart';
import 'firestore_paths.dart';

class FirestoreUserDirectory implements UserDirectory {
  FirestoreUserDirectory([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static AppUser? _parse(String uid, Map<String, dynamic>? d) {
    if (d == null) return null;
    return AppUser(
      uid: uid,
      displayName: (d['displayName'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      publicKey: (d['publicKey'] as String?) ?? '',
      signPublicKey: (d['signPublicKey'] as String?) ?? '',
      photoUrl: d['photoUrl'] as String?,
      about: (d['about'] as String?) ?? '',
      lastSeen: (d['lastSeen'] as Timestamp?)?.toDate(),
    );
  }

  @override
  Future<AppUser?> fetch(String uid) async {
    final snap = await _db.doc(FirestorePaths.user(uid)).get();
    return _parse(uid, snap.data());
  }

  @override
  Future<AppUser?> findByPhone(String phoneE164) async {
    final q = await _db.collection(FirestorePaths.users).where('phone', isEqualTo: phoneE164).limit(1).get();
    if (q.docs.isEmpty) return null;
    return _parse(q.docs.first.id, q.docs.first.data());
  }
}

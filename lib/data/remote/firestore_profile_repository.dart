import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/user.dart';
import '../../domain/repositories/profile_repository.dart';
import 'firestore_paths.dart';

class FirestoreProfileRepository implements ProfileRepository, ProfileEditGateway {
  FirestoreProfileRepository([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<AppUser?> fetch(String uid) async {
    final snap = await _db.doc(FirestorePaths.user(uid)).get();
    final d = snap.data();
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
  Future<void> save(AppUser user, {required bool isNew}) {
    return _db.doc(FirestorePaths.user(user.uid)).set(
      {
        'displayName': user.displayName,
        'phone': user.phone,
        'about': user.about,
        'publicKey': user.publicKey,
        if (user.signPublicKey.isNotEmpty) 'signPublicKey': user.signPublicKey,
        if (user.photoUrl != null) 'photoUrl': user.photoUrl,
        if (isNew) 'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateFields(String uid, {required String displayName, required String about}) {
    return _db.doc(FirestorePaths.user(uid)).set({'displayName': displayName, 'about': about}, SetOptions(merge: true));
  }

  @override
  Future<void> updateSignPublicKey(String uid, String signPublicKey) {
    return _db.doc(FirestorePaths.user(uid)).set({'signPublicKey': signPublicKey}, SetOptions(merge: true));
  }
}

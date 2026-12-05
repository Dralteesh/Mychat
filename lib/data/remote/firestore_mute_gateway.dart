import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/repositories/mute_gateway.dart';
import 'firestore_paths.dart';

class FirestoreMuteGateway implements MuteGateway {
  FirestoreMuteGateway([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String uid) => _db.collection(FirestorePaths.userMuted(uid));

  @override
  Stream<Set<String>> watchMuted(String uid) => _col(uid).snapshots().map((s) => {for (final d in s.docs) d.id});

  @override
  Future<void> setMuted(String uid, String conversationId, bool muted) {
    final doc = _col(uid).doc(conversationId);
    return muted ? doc.set({'mutedAt': FieldValue.serverTimestamp()}) : doc.delete();
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/group_rules.dart';
import '../../domain/repositories/group_gateway.dart';
import '../../domain/repositories/remote_chat_gateway.dart';
import 'firestore_paths.dart';

class FirestoreGroupGateway implements GroupGateway {
  FirestoreGroupGateway([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _timeout = Duration(seconds: 15);

  @override
  Future<void> create(String id, GroupState state, {required String createdBy}) => _run(() => _db
      .doc(FirestorePaths.conversation(id))
      .set({
        'kind': 'group',
        'title': state.title,
        'memberIds': state.memberIds,
        'adminIds': state.adminIds,
        'createdBy': createdBy,
        'updatedAt': FieldValue.serverTimestamp(),
      })
      .timeout(_timeout));

  @override
  Future<void> update(String id, GroupState state) => _run(() => _db
      .doc(FirestorePaths.conversation(id))
      .update({
        'title': state.title,
        'memberIds': state.memberIds,
        'adminIds': state.adminIds,
        'updatedAt': FieldValue.serverTimestamp(),
      })
      .timeout(_timeout));

  @override
  Future<void> delete(String id) => _run(() => _db.doc(FirestorePaths.conversation(id)).delete().timeout(_timeout));

  Future<void> _run(Future<void> Function() op) async {
    try {
      await op();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'invalid-argument') throw PermanentSendFailure(e.code);
      rethrow;
    }
  }
}

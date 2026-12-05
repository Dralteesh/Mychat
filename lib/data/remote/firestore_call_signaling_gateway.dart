import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/call.dart';
import '../../domain/repositories/call_signaling_gateway.dart';
import 'firestore_paths.dart';

class FirestoreCallSignalingGateway implements CallSignalingGateway {
  FirestoreCallSignalingGateway([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<void> createCall(CallSession s) => _db.doc(FirestorePaths.call(s.id)).set({
        'callerId': s.callerId,
        'calleeId': s.calleeId,
        'type': s.type.name,
        'state': s.state.name,
        'offer': s.offerSdp,
        'createdAt': Timestamp.fromDate(s.createdAt),
      });

  @override
  Future<void> setAnswer(String callId, String answerSdp) =>
      _db.doc(FirestorePaths.call(callId)).update({'answer': answerSdp, 'state': CallState.accepted.name});

  @override
  Future<void> updateState(String callId, CallState state) =>
      _db.doc(FirestorePaths.call(callId)).update({'state': state.name});

  @override
  Future<void> requestRestart(String callId, int seq, String offerSdp) =>
      _db.doc(FirestorePaths.call(callId)).update({'restartSeq': seq, 'restartOffer': offerSdp});

  @override
  Future<void> answerRestart(String callId, int seq, String answerSdp) =>
      _db.doc(FirestorePaths.call(callId)).update({'restartAnswerSeq': seq, 'restartAnswer': answerSdp});

  @override
  Stream<CallSession?> watchCall(String callId) =>
      _db.doc(FirestorePaths.call(callId)).snapshots().map((d) => d.exists ? _fromDoc(d.id, d.data()!) : null);

  @override
  Future<void> addCandidate(String callId, String side, IceCandidateData c) =>
      _db.collection(FirestorePaths.callCandidates(callId, side)).add(c.toMap());

  @override
  Stream<IceCandidateData> watchCandidates(String callId, String side) => _db
      .collection(FirestorePaths.callCandidates(callId, side))
      .snapshots()
      .expand((q) => q.docChanges.where((c) => c.type == DocumentChangeType.added))
      .map((c) => IceCandidateData.fromMap(Map<String, Object?>.from(c.doc.data()! as Map)));

  @override
  Stream<CallSession> incomingCalls(String myUid) => _db
      .collection(FirestorePaths.calls)
      .where('calleeId', isEqualTo: myUid)
      .where('state', isEqualTo: CallState.ringing.name)
      .snapshots()
      .expand((q) => q.docChanges.where((c) => c.type == DocumentChangeType.added))
      .map((c) => _fromDoc(c.doc.id, c.doc.data()! as Map<String, dynamic>));

  @override
  Future<void> deleteCandidates(String callId) async {
    for (final side in const ['caller', 'callee']) {
      final snap = await _db.collection(FirestorePaths.callCandidates(callId, side)).get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    }
  }

  CallSession _fromDoc(String id, Map<String, dynamic> d) => CallSession(
        id: id,
        callerId: d['callerId'] as String,
        calleeId: d['calleeId'] as String,
        type: CallType.values.byName(d['type'] as String),
        state: CallState.values.byName(d['state'] as String),
        createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        offerSdp: d['offer'] as String?,
        answerSdp: d['answer'] as String?,
        restartSeq: (d['restartSeq'] as num?)?.toInt() ?? 0,
        restartOfferSdp: d['restartOffer'] as String?,
        restartAnswerSeq: (d['restartAnswerSeq'] as num?)?.toInt() ?? 0,
        restartAnswerSdp: d['restartAnswer'] as String?,
      );
}

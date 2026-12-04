import '../entities/call.dart';

/// جهة التشوير (signaling). التنفيذ الفعلي: Firestore. لا يعرف شيئًا عن WebRTC.
abstract class CallSignalingGateway {
  Future<void> createCall(CallSession session);

  /// يرسل الـanswer ويحوّل الحالة إلى accepted.
  Future<void> setAnswer(String callId, String answerSdp);

  Future<void> updateState(String callId, CallState state);

  Stream<CallSession?> watchCall(String callId);

  /// side: 'caller' أو 'callee'.
  Future<void> addCandidate(String callId, String side, IceCandidateData candidate);

  Stream<IceCandidateData> watchCandidates(String callId, String side);

  /// المكالمات الواردة بحالة ringing للمستخدم.
  Stream<CallSession> incomingCalls(String myUid);

  Future<void> deleteCandidates(String callId);
}

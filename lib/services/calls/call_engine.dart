import '../../domain/entities/call.dart';

enum EngineConnection { connecting, connected, disconnected, failed }

/// واجهة محرّك الوسائط. المرحلة التالية تنفّذها فوق flutter_webrtc.
/// المتحكم (CallController) لا يعتمد على WebRTC مباشرة فيبقى قابلًا للاختبار.
abstract class CallEngine {
  /// ينشئ offer (المتصل).
  Future<String> createOffer(CallType type);

  /// يضبط offer الوارد وينشئ answer (المستقبِل).
  Future<String> acceptOffer(String offerSdp, CallType type);

  Future<void> setRemoteAnswer(String answerSdp);
  Future<void> addRemoteCandidate(IceCandidateData candidate);

  /// مرشّحات ICE المحلية فور توليدها.
  Stream<IceCandidateData> get localCandidates;
  Stream<EngineConnection> get connection;

  Future<void> setMuted(bool muted);
  Future<void> close();
}

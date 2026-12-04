import 'package:equatable/equatable.dart';

enum CallType { audio, video }

/// حالة المكالمة كما تُخزَّن في Firestore (انظر docs/firestore_schema.md).
enum CallState { ringing, accepted, ended, rejected, missed }

extension CallStateX on CallState {
  bool get isFinal => this == CallState.ended || this == CallState.rejected || this == CallState.missed;
}

/// مرشّح ICE بصيغة مستقلة عن مكتبة WebRTC.
class IceCandidateData extends Equatable {
  const IceCandidateData({required this.candidate, this.sdpMid, this.sdpMLineIndex});

  final String candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;

  Map<String, Object?> toMap() => {'candidate': candidate, 'sdpMid': sdpMid, 'sdpMLineIndex': sdpMLineIndex};

  factory IceCandidateData.fromMap(Map<String, Object?> m) => IceCandidateData(
        candidate: m['candidate'] as String,
        sdpMid: m['sdpMid'] as String?,
        sdpMLineIndex: (m['sdpMLineIndex'] as num?)?.toInt(),
      );

  @override
  List<Object?> get props => [candidate, sdpMid, sdpMLineIndex];
}

/// جلسة مكالمة (وثيقة calls/{id}).
class CallSession extends Equatable {
  const CallSession({
    required this.id,
    required this.callerId,
    required this.calleeId,
    required this.type,
    required this.state,
    required this.createdAt,
    this.offerSdp,
    this.answerSdp,
  });

  final String id;
  final String callerId;
  final String calleeId;
  final CallType type;
  final CallState state;
  final DateTime createdAt;
  final String? offerSdp;
  final String? answerSdp;

  CallSession copyWith({CallState? state, String? offerSdp, String? answerSdp}) => CallSession(
        id: id,
        callerId: callerId,
        calleeId: calleeId,
        type: type,
        state: state ?? this.state,
        createdAt: createdAt,
        offerSdp: offerSdp ?? this.offerSdp,
        answerSdp: answerSdp ?? this.answerSdp,
      );

  @override
  List<Object?> get props => [id, callerId, calleeId, type, state, createdAt, offerSdp, answerSdp];
}

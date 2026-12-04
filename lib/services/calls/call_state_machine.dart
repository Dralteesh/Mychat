/// مراحل المكالمة محليًا على الجهاز.
enum CallPhase { idle, outgoingRinging, incomingRinging, connecting, connected, ended }

enum CallEndReason { none, hangup, rejected, missed, remoteEnded, failed }

enum CallEvent {
  startOutgoing,
  receiveIncoming,
  localAccept,
  remoteAccepted,
  mediaConnected,
  localReject,
  remoteRejected,
  hangup,
  remoteEnded,
  timeout,
  failed,
}

class CallTransition {
  const CallTransition(this.phase, this.reason);
  final CallPhase phase;
  final CallEndReason reason;
}

/// منطق خالص: (مرحلة، حدث) ← مرحلة جديدة. الأحداث غير الصالحة تُتجاهل (تُعاد المرحلة نفسها).
class CallStateMachine {
  const CallStateMachine._();

  static CallTransition next(CallPhase from, CallEvent event) {
    CallTransition stay() => CallTransition(from, CallEndReason.none);
    CallTransition end(CallEndReason r) => CallTransition(CallPhase.ended, r);
    CallTransition go(CallPhase p) => CallTransition(p, CallEndReason.none);

    switch (from) {
      case CallPhase.idle:
        if (event == CallEvent.startOutgoing) return go(CallPhase.outgoingRinging);
        if (event == CallEvent.receiveIncoming) return go(CallPhase.incomingRinging);
        return stay();
      case CallPhase.outgoingRinging:
        switch (event) {
          case CallEvent.remoteAccepted:
            return go(CallPhase.connecting);
          case CallEvent.remoteRejected:
            return end(CallEndReason.rejected);
          case CallEvent.timeout:
            return end(CallEndReason.missed);
          case CallEvent.hangup:
            return end(CallEndReason.hangup);
          case CallEvent.remoteEnded:
            return end(CallEndReason.remoteEnded);
          case CallEvent.failed:
            return end(CallEndReason.failed);
          default:
            return stay();
        }
      case CallPhase.incomingRinging:
        switch (event) {
          case CallEvent.localAccept:
            return go(CallPhase.connecting);
          case CallEvent.localReject:
            return end(CallEndReason.rejected);
          case CallEvent.timeout:
            return end(CallEndReason.missed);
          case CallEvent.remoteEnded:
            return end(CallEndReason.remoteEnded);
          case CallEvent.failed:
            return end(CallEndReason.failed);
          default:
            return stay();
        }
      case CallPhase.connecting:
        switch (event) {
          case CallEvent.mediaConnected:
            return go(CallPhase.connected);
          case CallEvent.hangup:
            return end(CallEndReason.hangup);
          case CallEvent.remoteEnded:
            return end(CallEndReason.remoteEnded);
          case CallEvent.failed:
            return end(CallEndReason.failed);
          default:
            return stay();
        }
      case CallPhase.connected:
        switch (event) {
          case CallEvent.hangup:
            return end(CallEndReason.hangup);
          case CallEvent.remoteEnded:
            return end(CallEndReason.remoteEnded);
          case CallEvent.failed:
            return end(CallEndReason.failed);
          default:
            return stay();
        }
      case CallPhase.ended:
        return stay();
    }
  }
}

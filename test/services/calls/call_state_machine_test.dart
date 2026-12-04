import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/services/calls/call_state_machine.dart';

void main() {
  CallTransition t(CallPhase p, CallEvent e) => CallStateMachine.next(p, e);

  test('مكالمة صادرة ناجحة', () {
    var p = t(CallPhase.idle, CallEvent.startOutgoing).phase;
    expect(p, CallPhase.outgoingRinging);
    p = t(p, CallEvent.remoteAccepted).phase;
    expect(p, CallPhase.connecting);
    p = t(p, CallEvent.mediaConnected).phase;
    expect(p, CallPhase.connected);
    final end = t(p, CallEvent.hangup);
    expect(end.phase, CallPhase.ended);
    expect(end.reason, CallEndReason.hangup);
  });

  test('مكالمة واردة: قبول ثم اتصال', () {
    var p = t(CallPhase.idle, CallEvent.receiveIncoming).phase;
    expect(p, CallPhase.incomingRinging);
    p = t(p, CallEvent.localAccept).phase;
    expect(p, CallPhase.connecting);
  });

  test('رفض وانتهاء المهلة', () {
    expect(t(CallPhase.incomingRinging, CallEvent.localReject).reason, CallEndReason.rejected);
    expect(t(CallPhase.outgoingRinging, CallEvent.remoteRejected).reason, CallEndReason.rejected);
    expect(t(CallPhase.outgoingRinging, CallEvent.timeout).reason, CallEndReason.missed);
    expect(t(CallPhase.incomingRinging, CallEvent.timeout).reason, CallEndReason.missed);
  });

  test('الأحداث غير الصالحة تُتجاهل والمنتهية نهائية', () {
    expect(t(CallPhase.idle, CallEvent.hangup).phase, CallPhase.idle);
    expect(t(CallPhase.outgoingRinging, CallEvent.mediaConnected).phase, CallPhase.outgoingRinging);
    expect(t(CallPhase.connected, CallEvent.timeout).phase, CallPhase.connected);
    for (final e in CallEvent.values) {
      expect(t(CallPhase.ended, e).phase, CallPhase.ended);
    }
  });

  test('فشل الاتصال ينهي المكالمة', () {
    expect(t(CallPhase.connecting, CallEvent.failed).reason, CallEndReason.failed);
    expect(t(CallPhase.connected, CallEvent.remoteEnded).reason, CallEndReason.remoteEnded);
  });
}

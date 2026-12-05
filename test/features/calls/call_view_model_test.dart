import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/features/calls/call_view_model.dart';
import 'package:mychat/services/calls/call_state_machine.dart';

void main() {
  group('formatCallDuration', () {
    test('دقائق وثوانٍ', () {
      expect(formatCallDuration(Duration.zero), '00:00');
      expect(formatCallDuration(const Duration(seconds: 7)), '00:07');
      expect(formatCallDuration(const Duration(minutes: 12, seconds: 5)), '12:05');
    });

    test('بعد الساعة', () {
      expect(formatCallDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });

    test('السالب يُعامل صفرًا', () {
      expect(formatCallDuration(const Duration(seconds: -4)), '00:00');
    });
  });

  group('callStatusLabel', () {
    CallStatusLabel label(CallPhase p, [CallEndReason r = CallEndReason.none, bool video = false]) =>
        callStatusLabel(p, r, video: video);

    test('مراحل الرنين والاتصال', () {
      expect(label(CallPhase.outgoingRinging), CallStatusLabel.calling);
      expect(label(CallPhase.incomingRinging), CallStatusLabel.incomingAudio);
      expect(label(CallPhase.incomingRinging, CallEndReason.none, true), CallStatusLabel.incomingVideo);
      expect(label(CallPhase.connecting), CallStatusLabel.connecting);
      expect(label(CallPhase.connected), CallStatusLabel.connected);
    });

    test('انقطاع أثناء المكالمة المتصلة = إعادة اتصال، ولا أثر له في غيرها', () {
      expect(callStatusLabel(CallPhase.connected, CallEndReason.none, video: false, reconnecting: true),
          CallStatusLabel.reconnecting);
      expect(callStatusLabel(CallPhase.connected, CallEndReason.none, video: false), CallStatusLabel.connected);
      expect(callStatusLabel(CallPhase.connecting, CallEndReason.none, video: false, reconnecting: true),
          CallStatusLabel.connecting);
    });

    test('أسباب الانتهاء', () {
      expect(label(CallPhase.ended, CallEndReason.rejected), CallStatusLabel.declined);
      expect(label(CallPhase.ended, CallEndReason.missed), CallStatusLabel.noAnswer);
      expect(label(CallPhase.ended, CallEndReason.failed), CallStatusLabel.failed);
      expect(label(CallPhase.ended, CallEndReason.hangup), CallStatusLabel.ended);
      expect(label(CallPhase.ended, CallEndReason.remoteEnded), CallStatusLabel.ended);
    });
  });
}

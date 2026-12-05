import '../../services/calls/call_state_machine.dart';

/// نص الحالة المعروض (يُترجم في الواجهة). منطق خالص قابل للاختبار.
enum CallStatusLabel {
  calling,
  incomingAudio,
  incomingVideo,
  connecting,
  connected,
  reconnecting,
  ended,
  declined,
  noAnswer,
  failed,
}

CallStatusLabel callStatusLabel(
  CallPhase phase,
  CallEndReason reason, {
  required bool video,
  bool reconnecting = false,
}) =>
    switch (phase) {
      CallPhase.idle || CallPhase.outgoingRinging => CallStatusLabel.calling,
      CallPhase.incomingRinging => video ? CallStatusLabel.incomingVideo : CallStatusLabel.incomingAudio,
      CallPhase.connecting => CallStatusLabel.connecting,
      CallPhase.connected => reconnecting ? CallStatusLabel.reconnecting : CallStatusLabel.connected,
      CallPhase.ended => switch (reason) {
          CallEndReason.rejected => CallStatusLabel.declined,
          CallEndReason.missed => CallStatusLabel.noAnswer,
          CallEndReason.failed => CallStatusLabel.failed,
          CallEndReason.none || CallEndReason.hangup || CallEndReason.remoteEnded => CallStatusLabel.ended,
        },
    };

/// mm:ss، أو h:mm:ss بعد الساعة. القيم السالبة تُعامل صفرًا.
String formatCallDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// ثوابت المكالمات (المرحلة 7). التفاصيل في docs/calls.md.
class CallConstants {
  const CallConstants._();

  static const ringTimeout = Duration(seconds: 45);
  static const callerSide = 'caller';
  static const calleeSide = 'callee';
  static const iceDisconnectGrace = Duration(seconds: 10);
}

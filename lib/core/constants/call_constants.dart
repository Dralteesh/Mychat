/// ثوابت المكالمات (المرحلة 7). التفاصيل في docs/calls.md.
class CallConstants {
  const CallConstants._();

  static const ringTimeout = Duration(seconds: 45);
  /// سماحية فرق الساعات: مكالمة واردة أقدم من الرنين + هذه المدة تُعدّ فائتة ولا ترنّ.
  static const staleGrace = Duration(seconds: 15);
  static const callerSide = 'caller';
  static const calleeSide = 'callee';
  /// مهلة انقطاع ICE قبل اعتباره فشلًا. أطول من السابق (10 ث) كي تتسع لإعادة تفاوض ICE restart.
  static const iceDisconnectGrace = Duration(seconds: 20);

  /// ننتظر قليلًا بعد الانقطاع (كثير منها يعود وحده) ثم يطلب المتصل إعادة تفاوض.
  static const iceRestartDelay = Duration(seconds: 2);

  /// أقصى محاولات ICE restart المتتالية للانقطاع الواحد.
  static const maxIceRestarts = 3;
}

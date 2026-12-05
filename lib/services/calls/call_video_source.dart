import 'package:flutter_webrtc/flutter_webrtc.dart';

/// مصدر الفيديو لمكالمة جارية، تنفّذه فوق WebRTC [WebRtcCallEngine] وتقرؤه الواجهة فقط.
/// منفصل عن [CallEngine] كي لا يعتمد المتحكم على أنواع WebRTC.
abstract class CallVideoSource {
  /// كاميرتي (null في المكالمة الصوتية أو قبل التجهيز).
  MediaStream? get localStream;

  /// فيديو الطرف الآخر (null حتى يصل أول مسار فيديو).
  MediaStream? get remoteStream;

  /// الكاميرا مفعّلة (لا يعني وجود مسار فيديو).
  bool get cameraOn;

  /// يصدر عند أي تغيّر في المجريين أو حالة الكاميرا.
  Stream<void> get streamsChanged;

  Future<void> setCameraEnabled(bool enabled);

  Future<void> switchCamera();
}

import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/constants/call_constants.dart';
import '../../domain/entities/call.dart';
import 'call_engine.dart';
import 'call_video_source.dart';

/// رُفض إذن الميكروفون.
class MicrophonePermissionDenied implements Exception {
  const MicrophonePermissionDenied();

  @override
  String toString() => 'MicrophonePermissionDenied';
}

/// رُفض إذن الكاميرا (مكالمة فيديو).
class CameraPermissionDenied implements Exception {
  const CameraPermissionDenied();

  @override
  String toString() => 'CameraPermissionDenied';
}

/// يحوّل حالة ICE إلى حالة المحرّك. null = لا يهمّ المتحكم.
EngineConnection? mapIceState(RTCIceConnectionState s) {
  switch (s) {
    case RTCIceConnectionState.RTCIceConnectionStateConnected:
    case RTCIceConnectionState.RTCIceConnectionStateCompleted:
      return EngineConnection.connected;
    case RTCIceConnectionState.RTCIceConnectionStateDisconnected:
      return EngineConnection.disconnected;
    case RTCIceConnectionState.RTCIceConnectionStateFailed:
      return EngineConnection.failed;
    case RTCIceConnectionState.RTCIceConnectionStateNew:
    case RTCIceConnectionState.RTCIceConnectionStateChecking:
      return EngineConnection.connecting;
    default:
      return null;
  }
}

/// محرّك مكالمة 1:1 (صوت أو فيديو) فوق flutter_webrtc. الفيديو بكاميرا واحدة وتبديل أمامية/خلفية.
///
/// نسخة واحدة تخدم مكالمة واحدة في كل مرة: كل مكالمة تبدأ بقناتين جديدتين،
/// وأحداثها تتجمّع حتى يشترك المتحكم (كي لا يضيع مرشّح ICE ظهر قبل الاشتراك).
class WebRtcCallEngine implements CallEngine, CallVideoSource {
  WebRtcCallEngine({required this.iceServers});

  final List<Map<String, Object>> iceServers;

  RTCPeerConnection? _pc;
  MediaStream? _local;
  StreamController<IceCandidateData> _candidates = StreamController<IceCandidateData>();
  StreamController<EngineConnection> _connection = StreamController<EngineConnection>();
  final _pendingRemote = <IceCandidateData>[];
  bool _remoteSet = false;
  bool _muted = false;
  bool _video = false;
  bool _cameraOn = true;
  MediaStream? _remote;
  final StreamController<void> _streams = StreamController<void>.broadcast();
  Timer? _grace;

  @override
  MediaStream? get localStream => _video ? _local : null;

  @override
  MediaStream? get remoteStream => _remote;

  @override
  bool get cameraOn => _cameraOn;

  @override
  Stream<void> get streamsChanged => _streams.stream;

  void _notify() {
    if (!_streams.isClosed) _streams.add(null);
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    _cameraOn = enabled;
    for (final track in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = enabled;
    }
    _notify();
  }

  @override
  Future<void> switchCamera() async {
    final tracks = _local?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (_) {
      // جهاز بكاميرا واحدة: لا شيء يُبدَّل.
    }
  }

  @override
  Stream<IceCandidateData> get localCandidates => _candidates.stream;

  @override
  Stream<EngineConnection> get connection => _connection.stream;

  Future<RTCPeerConnection> _open(CallType type) async {
    await _teardown();
    _video = type == CallType.video;
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) throw const MicrophonePermissionDenied();
    if (_video) {
      final cam = await Permission.camera.request();
      if (!cam.isGranted) throw const CameraPermissionDenied();
    }

    _candidates = StreamController<IceCandidateData>();
    _connection = StreamController<EngineConnection>();

    final pc = await createPeerConnection({'iceServers': iceServers, 'sdpSemantics': 'unified-plan'});
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': _video ? {'facingMode': 'user'} : false,
    });
    for (final track in stream.getAudioTracks()) {
      track.enabled = !_muted;
      await pc.addTrack(track, stream);
    }
    for (final track in stream.getVideoTracks()) {
      track.enabled = _cameraOn;
      await pc.addTrack(track, stream);
    }

    pc.onIceCandidate = (c) {
      final text = c.candidate;
      if (text == null || text.isEmpty || _candidates.isClosed) return;
      _candidates.add(IceCandidateData(candidate: text, sdpMid: c.sdpMid, sdpMLineIndex: c.sdpMLineIndex));
    };
    pc.onIceConnectionState = _onIceState;
    pc.onTrack = (event) {
      if (event.track.kind == 'video' && event.streams.isNotEmpty) {
        _remote = event.streams.first;
        _notify();
      }
    };

    _pc = pc;
    _local = stream;
    _notify();
    return pc;
  }

  void _onIceState(RTCIceConnectionState state) {
    final mapped = mapIceState(state);
    if (mapped == null || _connection.isClosed) return;

    if (mapped == EngineConnection.disconnected) {
      // انقطاع عابر شائع على الشبكات المتنقلة: نُعلم المتحكم فورًا (لعرض «إعادة الاتصال») ونمهله قبل اعتباره فشلًا.
      if (_grace == null) _connection.add(EngineConnection.disconnected);
      _grace ??= Timer(CallConstants.iceDisconnectGrace, () {
        _grace = null;
        if (!_connection.isClosed) _connection.add(EngineConnection.failed);
      });
      return;
    }
    _grace?.cancel();
    _grace = null;
    _connection.add(mapped);
  }

  @override
  Future<String> createOffer(CallType type) async {
    final pc = await _open(type);
    final offer = await pc.createOffer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': _video ? 1 : 0});
    await pc.setLocalDescription(offer);
    return offer.sdp!;
  }

  @override
  Future<String> acceptOffer(String offerSdp, CallType type) async {
    final pc = await _open(type);
    await pc.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
    await _markRemoteSet();
    final answer = await pc.createAnswer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': _video ? 1 : 0});
    await pc.setLocalDescription(answer);
    return answer.sdp!;
  }

  @override
  Future<String> createRestartOffer() async {
    final pc = _pc;
    if (pc == null) throw StateError('لا اتصال قائم');
    // IceRestart قيد libwebrtc الأصلي (mandatory)، وiceRestart للويب. الباقي كما في createOffer.
    final offer = await pc.createOffer({
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': _video ? 1 : 0,
      'iceRestart': true,
      'mandatory': {'IceRestart': true},
    });
    await pc.setLocalDescription(offer);
    return offer.sdp!;
  }

  @override
  Future<String> acceptRestartOffer(String offerSdp) async {
    final pc = _pc;
    if (pc == null) throw StateError('لا اتصال قائم');
    await pc.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
    final answer = await pc.createAnswer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': _video ? 1 : 0});
    await pc.setLocalDescription(answer);
    return answer.sdp!;
  }

  @override
  Future<void> setRemoteAnswer(String answerSdp) async {
    final pc = _pc;
    if (pc == null) return;
    await pc.setRemoteDescription(RTCSessionDescription(answerSdp, 'answer'));
    await _markRemoteSet();
  }

  /// مرشّحات الطرف الآخر قد تصل قبل الوصف البعيد؛ نحتفظ بها ثم نضيفها.
  Future<void> _markRemoteSet() async {
    _remoteSet = true;
    final queued = List<IceCandidateData>.of(_pendingRemote);
    _pendingRemote.clear();
    for (final c in queued) {
      await _add(c);
    }
  }

  @override
  Future<void> addRemoteCandidate(IceCandidateData candidate) async {
    if (_pc == null) return;
    if (!_remoteSet) {
      _pendingRemote.add(candidate);
      return;
    }
    await _add(candidate);
  }

  Future<void> _add(IceCandidateData c) async {
    try {
      await _pc?.addCandidate(RTCIceCandidate(c.candidate, c.sdpMid, c.sdpMLineIndex));
    } catch (_) {
      // مرشّح تالف أو متأخر لا يستحق إنهاء المكالمة.
    }
  }

  @override
  Future<void> setMuted(bool muted) async {
    _muted = muted;
    for (final track in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> close() => _teardown();

  Future<void> _teardown() async {
    _grace?.cancel();
    _grace = null;
    final pc = _pc;
    final local = _local;
    _pc = null;
    _local = null;
    _remoteSet = false;
    _muted = false;
    _video = false;
    _cameraOn = true;
    _remote = null;
    _pendingRemote.clear();
    // الواجهة تفصل العارضات قبل إتلاف المجاري.
    _notify();

    try {
      for (final track in local?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
      await local?.dispose();
    } catch (_) {}
    try {
      await pc?.close();
      await pc?.dispose();
    } catch (_) {}

    // لا ننتظر close(): قناة أحادية الاشتراك بلا مشترك لا يكتمل إغلاقها.
    if (!_candidates.isClosed) unawaited(_candidates.close());
    if (!_connection.isClosed) unawaited(_connection.close());
  }
}

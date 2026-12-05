import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mychat/services/calls/call_engine.dart';
import 'package:mychat/services/calls/webrtc_call_engine.dart';

void main() {
  test('تحويل حالات ICE إلى حالات المحرّك', () {
    expect(mapIceState(RTCIceConnectionState.RTCIceConnectionStateConnected), EngineConnection.connected);
    expect(mapIceState(RTCIceConnectionState.RTCIceConnectionStateCompleted), EngineConnection.connected);
    expect(mapIceState(RTCIceConnectionState.RTCIceConnectionStateDisconnected), EngineConnection.disconnected);
    expect(mapIceState(RTCIceConnectionState.RTCIceConnectionStateFailed), EngineConnection.failed);
    expect(mapIceState(RTCIceConnectionState.RTCIceConnectionStateChecking), EngineConnection.connecting);
    expect(mapIceState(RTCIceConnectionState.RTCIceConnectionStateClosed), isNull);
  });
}

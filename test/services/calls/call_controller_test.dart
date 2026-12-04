import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/call.dart';
import 'package:mychat/domain/repositories/call_signaling_gateway.dart';
import 'package:mychat/services/calls/call_controller.dart';
import 'package:mychat/services/calls/call_engine.dart';
import 'package:mychat/services/calls/call_state_machine.dart';

/// تشوير في الذاكرة يشاركه الطرفان.
class MemorySignaling implements CallSignalingGateway {
  final calls = <String, CallSession>{};
  final _callStreams = <String, StreamController<CallSession?>>{};
  final _candStreams = <String, StreamController<IceCandidateData>>{};
  final incoming = StreamController<CallSession>.broadcast();

  StreamController<CallSession?> _cs(String id) =>
      _callStreams.putIfAbsent(id, () => StreamController<CallSession?>.broadcast(sync: true));
  StreamController<IceCandidateData> _ks(String id, String side) =>
      _candStreams.putIfAbsent('$id/$side', () => StreamController<IceCandidateData>.broadcast(sync: true));

  void _put(CallSession s) {
    calls[s.id] = s;
    _cs(s.id).add(s);
  }

  @override
  Future<void> createCall(CallSession s) async {
    _put(s);
    incoming.add(s);
  }

  @override
  Future<void> setAnswer(String id, String sdp) async =>
      _put(calls[id]!.copyWith(answerSdp: sdp, state: CallState.accepted));

  @override
  Future<void> updateState(String id, CallState state) async => _put(calls[id]!.copyWith(state: state));

  @override
  Stream<CallSession?> watchCall(String id) => _cs(id).stream;

  @override
  Future<void> addCandidate(String id, String side, IceCandidateData c) async => _ks(id, side).add(c);

  @override
  Stream<IceCandidateData> watchCandidates(String id, String side) => _ks(id, side).stream;

  @override
  Stream<CallSession> incomingCalls(String myUid) => incoming.stream.where((s) => s.calleeId == myUid);

  @override
  Future<void> deleteCandidates(String id) async {}
}

class FakeEngine implements CallEngine {
  final remoteAnswers = <String>[];
  final remoteCandidates = <IceCandidateData>[];
  final _cands = StreamController<IceCandidateData>.broadcast(sync: true);
  final _conn = StreamController<EngineConnection>.broadcast(sync: true);
  bool closed = false;
  bool muted = false;

  void emitCandidate(IceCandidateData c) => _cands.add(c);
  void emitConnection(EngineConnection c) => _conn.add(c);

  @override
  Future<String> createOffer(CallType type) async => 'offer-${type.name}';
  @override
  Future<String> acceptOffer(String offerSdp, CallType type) async => 'answer-for-$offerSdp';
  @override
  Future<void> setRemoteAnswer(String sdp) async => remoteAnswers.add(sdp);
  @override
  Future<void> addRemoteCandidate(IceCandidateData c) async => remoteCandidates.add(c);
  @override
  Stream<IceCandidateData> get localCandidates => _cands.stream;
  @override
  Stream<EngineConnection> get connection => _conn.stream;
  @override
  Future<void> setMuted(bool m) async => muted = m;
  @override
  Future<void> close() async => closed = true;
}

Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  late MemorySignaling net;
  late FakeEngine aEngine;
  late FakeEngine bEngine;
  late CallController a;
  late CallController b;

  setUp(() {
    net = MemorySignaling();
    aEngine = FakeEngine();
    bEngine = FakeEngine();
    a = CallController(
        myUid: 'a', gateway: net, engine: aEngine, ringTimeout: const Duration(milliseconds: 80), idGenerator: () => 'c1');
    b = CallController(myUid: 'b', gateway: net, engine: bEngine, ringTimeout: const Duration(milliseconds: 80));
    net.incomingCalls('b').listen(b.onIncoming);
  });

  tearDown(() async {
    await a.dispose();
    await b.dispose();
  });

  test('مكالمة كاملة: رنين ← قبول ← اتصال ← إنهاء', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    expect(a.snapshot.phase, CallPhase.outgoingRinging);
    expect(b.snapshot.phase, CallPhase.incomingRinging);
    expect(net.calls['c1']!.offerSdp, 'offer-audio');

    await b.accept();
    await pump();
    expect(b.snapshot.phase, CallPhase.connecting);
    expect(a.snapshot.phase, CallPhase.connecting);
    expect(aEngine.remoteAnswers, ['answer-for-offer-audio']);

    const cand = IceCandidateData(candidate: 'x', sdpMid: '0', sdpMLineIndex: 0);
    aEngine.emitCandidate(cand);
    bEngine.emitCandidate(cand);
    await pump();
    expect(bEngine.remoteCandidates, [cand]);
    expect(aEngine.remoteCandidates, [cand]);

    aEngine.emitConnection(EngineConnection.connected);
    bEngine.emitConnection(EngineConnection.connected);
    expect(a.snapshot.phase, CallPhase.connected);
    expect(b.snapshot.phase, CallPhase.connected);

    await a.hangup();
    await pump();
    expect(a.snapshot.reason, CallEndReason.hangup);
    expect(b.snapshot.phase, CallPhase.ended);
    expect(b.snapshot.reason, CallEndReason.remoteEnded);
    expect(aEngine.closed && bEngine.closed, isTrue);
  });

  test('رفض المستقبِل', () async {
    await a.startCall('b', CallType.video);
    await pump();
    await b.reject();
    await pump();
    expect(a.snapshot.phase, CallPhase.ended);
    expect(a.snapshot.reason, CallEndReason.rejected);
    expect(net.calls['c1']!.state, CallState.rejected);
  });

  test('انتهاء مهلة الرنين = فائتة', () async {
    await a.startCall('b', CallType.audio);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(a.snapshot.reason, CallEndReason.missed);
    expect(net.calls['c1']!.state, CallState.missed);
    expect(b.snapshot.phase, CallPhase.ended);
  });

  test('المشغول يرفض المكالمة الثانية تلقائيًا', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    final other = CallSession(
        id: 'c2', callerId: 'z', calleeId: 'b', type: CallType.audio, state: CallState.ringing, createdAt: DateTime(2026), offerSdp: 'o');
    net.calls['c2'] = other;
    net._cs('c2');
    await b.onIncoming(other);
    expect(net.calls['c2']!.state, CallState.rejected);
    expect(b.snapshot.session!.id, 'c1');
  });

  test('لا اتصال بالنفس ولا مكالمتان معًا', () async {
    await a.startCall('a', CallType.audio);
    expect(a.snapshot.phase, CallPhase.idle);
    await a.startCall('b', CallType.audio);
    await a.startCall('b', CallType.video);
    expect(net.calls.length, 1);
  });

  test('فشل الوسائط ينهي المكالمة ويُبلغ الطرف الآخر', () async {
    await a.startCall('b', CallType.audio);
    await b.accept();
    await pump();
    aEngine.emitConnection(EngineConnection.failed);
    await pump();
    expect(a.snapshot.reason, CallEndReason.failed);
    expect(b.snapshot.reason, CallEndReason.remoteEnded);
  });

  test('كتم الصوت', () async {
    await a.setMuted(true);
    expect(aEngine.muted, isTrue);
    expect(a.snapshot.muted, isTrue);
  });
}

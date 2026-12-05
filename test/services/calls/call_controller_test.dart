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
  Future<void> requestRestart(String id, int seq, String sdp) async =>
      _put(calls[id]!.copyWith(restartSeq: seq, restartOfferSdp: sdp));

  @override
  Future<void> answerRestart(String id, int seq, String sdp) async =>
      _put(calls[id]!.copyWith(restartAnswerSeq: seq, restartAnswerSdp: sdp));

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
  bool failOffer = false;
  bool failAccept = false;
  bool failRestart = false;
  int restartOffers = 0;
  final acceptedRestartOffers = <String>[];

  void emitCandidate(IceCandidateData c) => _cands.add(c);
  void emitConnection(EngineConnection c) => _conn.add(c);

  @override
  Future<String> createOffer(CallType type) async {
    if (failOffer) throw Exception('mic');
    return 'offer-${type.name}';
  }

  @override
  Future<String> acceptOffer(String offerSdp, CallType type) async {
    if (failAccept) throw Exception('mic');
    return 'answer-for-$offerSdp';
  }

  @override
  Future<String> createRestartOffer() async => 'restart-offer-${++restartOffers}';

  @override
  Future<String> acceptRestartOffer(String offerSdp) async {
    if (failRestart) throw Exception('restart');
    acceptedRestartOffers.add(offerSdp);
    return 'restart-answer-for-$offerSdp';
  }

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
        myUid: 'a',
        gateway: net,
        engine: aEngine,
        ringTimeout: const Duration(milliseconds: 80),
        restartDelay: const Duration(milliseconds: 20),
        idGenerator: () => 'c1');
    b = CallController(
        myUid: 'b',
        gateway: net,
        engine: bEngine,
        // أطول من المتصل كي يحسم المتصل الفوات أولًا (لا سباق بين مؤقتين متساويين).
        ringTimeout: const Duration(milliseconds: 400),
        restartDelay: const Duration(milliseconds: 20));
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

  test('انقطاع الوسائط بعد الاتصال: إعادة اتصال ثم عودة دون إنهاء المكالمة', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    await b.accept();
    await pump();
    aEngine.emitConnection(EngineConnection.connected);
    expect(a.snapshot.reconnecting, isFalse);

    aEngine.emitConnection(EngineConnection.disconnected);
    expect(a.snapshot.phase, CallPhase.connected);
    expect(a.snapshot.reconnecting, isTrue);

    aEngine.emitConnection(EngineConnection.connected);
    expect(a.snapshot.phase, CallPhase.connected);
    expect(a.snapshot.reconnecting, isFalse);
  });

  test('الانقطاع قبل الاتصال لا يعدّ إعادة اتصال', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    await b.accept();
    await pump();
    aEngine.emitConnection(EngineConnection.disconnected);
    expect(a.snapshot.phase, CallPhase.connecting);
    expect(a.snapshot.reconnecting, isFalse);
  });

  test('الفشل بعد الانقطاع ينهي المكالمة ويصفّر إعادة الاتصال', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    await b.accept();
    await pump();
    aEngine.emitConnection(EngineConnection.connected);
    aEngine.emitConnection(EngineConnection.disconnected);
    aEngine.emitConnection(EngineConnection.failed);
    expect(a.snapshot.phase, CallPhase.ended);
    expect(a.snapshot.reason, CallEndReason.failed);
    expect(a.snapshot.reconnecting, isFalse);
  });

  Future<void> connectBoth() async {
    await a.startCall('b', CallType.audio);
    await pump();
    await b.accept();
    await pump();
    aEngine.emitConnection(EngineConnection.connected);
    bEngine.emitConnection(EngineConnection.connected);
  }

  test('ICE restart: المتصل يرسل offer والمستقبِل يجيب والمتصل يطبّق الجواب', () async {
    await connectBoth();
    aEngine.emitConnection(EngineConnection.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final c = net.calls['c1']!;
    expect(c.restartSeq, 1);
    expect(c.restartOfferSdp, 'restart-offer-1');
    expect(bEngine.acceptedRestartOffers, ['restart-offer-1']);
    expect(c.restartAnswerSeq, 1);
    expect(aEngine.remoteAnswers, contains('restart-answer-for-restart-offer-1'));
    expect(a.snapshot.phase, CallPhase.connected);
  });

  test('عاد الاتصال قبل المهلة: لا restart', () async {
    await connectBoth();
    aEngine.emitConnection(EngineConnection.disconnected);
    aEngine.emitConnection(EngineConnection.connected);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(aEngine.restartOffers, 0);
    expect(net.calls['c1']!.restartSeq, 0);
  });

  test('المستقبِل لا يبادر بإعادة التفاوض عند انقطاعه', () async {
    await connectBoth();
    bEngine.emitConnection(EngineConnection.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(bEngine.restartOffers, 0);
    expect(aEngine.restartOffers, 0);
  });

  test('المحاولات محدودة بـmaxIceRestarts إن لم يأتِ جواب', () async {
    await connectBoth();
    bEngine.failRestart = true;
    aEngine.emitConnection(EngineConnection.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(aEngine.restartOffers, 3);
    expect(a.snapshot.phase, CallPhase.connected, reason: 'الحسم للمحرّك بعد مهلة ICE لا للمتحكم');
  });

  test('جواب متأخر لمحاولة سابقة لا يُطبَّق، وجواب الأحدث يُطبَّق مرة واحدة', () async {
    await connectBoth();
    bEngine.failRestart = true;
    aEngine.emitConnection(EngineConnection.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 40)); // محاولتان على الأقل
    expect(aEngine.restartOffers, greaterThanOrEqualTo(1));

    // جواب برقم قديم (0 < المعلّق) لا يُطبَّق
    await net.answerRestart('c1', 99, 'stale-answer');
    expect(aEngine.remoteAnswers, isNot(contains('stale-answer')));

    final pending = aEngine.restartOffers;
    await net.answerRestart('c1', pending, 'fresh-answer');
    await net.answerRestart('c1', pending, 'fresh-answer'); // تكرار
    expect(aEngine.remoteAnswers.where((x) => x == 'fresh-answer').length, 1);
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
        id: 'c2', callerId: 'z', calleeId: 'b', type: CallType.audio, state: CallState.ringing, createdAt: DateTime.now(), offerSdp: 'o');
    net.calls['c2'] = other;
    net._cs('c2');
    await b.onIncoming(other);
    expect(net.calls['c2']!.state, CallState.rejected);
    expect(b.snapshot.session!.id, 'c1');
  });

  test('مكالمة واردة قديمة (ringing عالقة) لا ترنّ وتُعلَّم فائتة', () async {
    final old = CallSession(
        id: 'c3',
        callerId: 'z',
        calleeId: 'b',
        type: CallType.audio,
        state: CallState.ringing,
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        offerSdp: 'o');
    net.calls['c3'] = old;
    net._cs('c3');
    await b.onIncoming(old);
    expect(b.snapshot.phase, CallPhase.idle);
    expect(net.calls['c3']!.state, CallState.missed);
  });

  test('مكالمة واردة حديثة تُقبل رغم فرق ساعة بسيط', () async {
    final fresh = CallSession(
        id: 'c4',
        callerId: 'z',
        calleeId: 'b',
        type: CallType.audio,
        state: CallState.ringing,
        createdAt: DateTime.now().subtract(const Duration(seconds: 5)),
        offerSdp: 'o');
    net.calls['c4'] = fresh;
    net._cs('c4');
    await b.onIncoming(fresh);
    expect(b.snapshot.phase, CallPhase.incomingRinging);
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

  test('acknowledgeEnded يعيد idle بعد الانتهاء فقط', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    a.acknowledgeEnded();
    expect(a.snapshot.phase, CallPhase.outgoingRinging);
    await a.hangup();
    await pump();
    expect(a.snapshot.phase, CallPhase.ended);
    a.acknowledgeEnded();
    expect(a.snapshot.phase, CallPhase.idle);
    expect(a.snapshot.session, isNull);
  });

  test('فشل المحرّك عند البدء (مثل رفض الميكروفون) لا يترك حالة عالقة', () async {
    aEngine.failOffer = true;
    expect(await a.startCall('b', CallType.audio), isFalse);
    expect(a.snapshot.phase, CallPhase.idle);
    expect(net.calls, isEmpty);
  });

  test('فشل المحرّك عند القبول يرفض المكالمة ويُبلغ المتصل', () async {
    await a.startCall('b', CallType.audio);
    await pump();
    bEngine.failAccept = true;
    await b.accept();
    await pump();
    expect(b.snapshot.reason, CallEndReason.failed);
    expect(net.calls['c1']!.state, CallState.rejected);
    expect(a.snapshot.reason, CallEndReason.rejected);
  });
}

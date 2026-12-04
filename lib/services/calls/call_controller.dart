import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../core/constants/call_constants.dart';
import '../../domain/entities/call.dart';
import '../../domain/repositories/call_signaling_gateway.dart';
import 'call_engine.dart';
import 'call_state_machine.dart';

class CallSnapshot {
  const CallSnapshot({
    this.phase = CallPhase.idle,
    this.reason = CallEndReason.none,
    this.session,
    this.muted = false,
  });

  final CallPhase phase;
  final CallEndReason reason;
  final CallSession? session;
  final bool muted;

  CallSnapshot copyWith({CallPhase? phase, CallEndReason? reason, CallSession? session, bool? muted}) =>
      CallSnapshot(
        phase: phase ?? this.phase,
        reason: reason ?? this.reason,
        session: session ?? this.session,
        muted: muted ?? this.muted,
      );
}

/// ينسّق التشوير + المحرّك + الآلة الحالية لمكالمة واحدة. منطق خالص قابل للاختبار.
class CallController {
  CallController({
    required this.myUid,
    required this.gateway,
    required this.engine,
    this.ringTimeout = CallConstants.ringTimeout,
    DateTime Function()? clock,
    String Function()? idGenerator,
  })  : _clock = clock ?? DateTime.now,
        _newId = idGenerator ?? (() => const Uuid().v4());

  final String myUid;
  final CallSignalingGateway gateway;
  final CallEngine engine;
  final Duration ringTimeout;
  final DateTime Function() _clock;
  final String Function() _newId;

  final _out = StreamController<CallSnapshot>.broadcast();
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _ringTimer;
  CallSnapshot _snap = const CallSnapshot();

  CallSnapshot get snapshot => _snap;
  Stream<CallSnapshot> get snapshots => _out.stream;

  bool get _isCaller => _snap.session?.callerId == myUid;

  /// اتصال صادر. يتجاهل الطلب إن كانت هناك مكالمة جارية.
  Future<void> startCall(String calleeId, CallType type) async {
    if (_snap.phase != CallPhase.idle || calleeId == myUid) return;
    final offer = await engine.createOffer(type);
    final session = CallSession(
      id: _newId(),
      callerId: myUid,
      calleeId: calleeId,
      type: type,
      state: CallState.ringing,
      createdAt: _clock(),
      offerSdp: offer,
    );
    _apply(CallEvent.startOutgoing, session: session);
    _wireEngine(session, mySide: CallConstants.callerSide);
    await gateway.createCall(session);
    _subs.add(gateway.watchCall(session.id).listen(_onRemoteSession));
    _subs.add(gateway.watchCandidates(session.id, CallConstants.calleeSide).listen(engine.addRemoteCandidate));
    _ringTimer = Timer(ringTimeout, () => _onTimeout(session.id));
  }

  /// استقبال مكالمة واردة (من incomingCalls). يتجاهلها إن كنت مشغولًا.
  Future<void> onIncoming(CallSession session) async {
    if (session.calleeId != myUid) return;
    if (_snap.phase != CallPhase.idle) {
      await gateway.updateState(session.id, CallState.rejected); // مشغول
      return;
    }
    _apply(CallEvent.receiveIncoming, session: session);
    _subs.add(gateway.watchCall(session.id).listen(_onRemoteSession));
    _ringTimer = Timer(ringTimeout, () => _onTimeout(session.id));
  }

  Future<void> accept() async {
    final s = _snap.session;
    if (_snap.phase != CallPhase.incomingRinging || s == null || s.offerSdp == null) return;
    _ringTimer?.cancel();
    final answer = await engine.acceptOffer(s.offerSdp!, s.type);
    _apply(CallEvent.localAccept);
    _wireEngine(s, mySide: CallConstants.calleeSide);
    _subs.add(gateway.watchCandidates(s.id, CallConstants.callerSide).listen(engine.addRemoteCandidate));
    await gateway.setAnswer(s.id, answer);
  }

  Future<void> reject() async {
    final s = _snap.session;
    if (_snap.phase != CallPhase.incomingRinging || s == null) return;
    _apply(CallEvent.localReject);
    await gateway.updateState(s.id, CallState.rejected);
    await _cleanup();
  }

  Future<void> hangup() async {
    final s = _snap.session;
    if (s == null || _snap.phase == CallPhase.idle || _snap.phase == CallPhase.ended) return;
    _apply(CallEvent.hangup);
    await gateway.updateState(s.id, CallState.ended);
    await _cleanup();
  }

  Future<void> setMuted(bool muted) async {
    await engine.setMuted(muted);
    _emit(_snap.copyWith(muted: muted));
  }

  Future<void> dispose() async {
    await _cleanup();
    await _out.close();
  }

  // ── داخلي ──

  void _wireEngine(CallSession s, {required String mySide}) {
    _subs.add(engine.localCandidates.listen((c) => gateway.addCandidate(s.id, mySide, c)));
    _subs.add(engine.connection.listen((c) {
      if (c == EngineConnection.connected) {
        _apply(CallEvent.mediaConnected);
      } else if (c == EngineConnection.failed) {
        _apply(CallEvent.failed);
        _finishRemote(s.id, CallState.ended);
      }
    }));
  }

  void _onRemoteSession(CallSession? s) {
    if (s == null) return;
    final current = _snap.session;
    if (current == null || current.id != s.id) return;
    switch (s.state) {
      case CallState.accepted:
        if (_isCaller && _snap.phase == CallPhase.outgoingRinging && s.answerSdp != null) {
          _ringTimer?.cancel();
          _apply(CallEvent.remoteAccepted, session: s);
          unawaited(engine.setRemoteAnswer(s.answerSdp!));
        }
      case CallState.rejected:
        _apply(CallEvent.remoteRejected);
        unawaited(_cleanup());
      case CallState.missed:
      case CallState.ended:
        _apply(CallEvent.remoteEnded);
        unawaited(_cleanup());
      case CallState.ringing:
        break;
    }
  }

  void _onTimeout(String callId) {
    if (_snap.session?.id != callId) return;
    final before = _snap.phase;
    _apply(CallEvent.timeout);
    if (_snap.phase == CallPhase.ended && before != CallPhase.ended) {
      unawaited(gateway.updateState(callId, CallState.missed).then((_) => _cleanup()));
    }
  }

  void _finishRemote(String callId, CallState state) {
    unawaited(gateway.updateState(callId, state).then((_) => _cleanup()));
  }

  void _apply(CallEvent e, {CallSession? session}) {
    final t = CallStateMachine.next(_snap.phase, e);
    if (t.phase == _snap.phase && session == null) return;
    _emit(_snap.copyWith(phase: t.phase, reason: t.reason == CallEndReason.none ? null : t.reason, session: session));
  }

  void _emit(CallSnapshot s) {
    _snap = s;
    if (!_out.isClosed) _out.add(s);
  }

  Future<void> _cleanup() async {
    _ringTimer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final id = _snap.session?.id;
    await engine.close();
    if (id != null && _isCaller) {
      await gateway.deleteCandidates(id);
    }
  }
}

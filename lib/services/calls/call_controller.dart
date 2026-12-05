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
    this.reconnecting = false,
  });

  final CallPhase phase;
  final CallEndReason reason;
  final CallSession? session;
  final bool muted;

  /// انقطاع عابر في الوسائط أثناء مكالمة متصلة (ننتظر عودتها قبل اعتبارها فاشلة).
  final bool reconnecting;

  CallSnapshot copyWith({
    CallPhase? phase,
    CallEndReason? reason,
    CallSession? session,
    bool? muted,
    bool? reconnecting,
  }) =>
      CallSnapshot(
        phase: phase ?? this.phase,
        reason: reason ?? this.reason,
        session: session ?? this.session,
        muted: muted ?? this.muted,
        reconnecting: reconnecting ?? this.reconnecting,
      );
}

/// ينسّق التشوير + المحرّك + الآلة الحالية لمكالمة واحدة. منطق خالص قابل للاختبار.
class CallController {
  CallController({
    required this.myUid,
    required this.gateway,
    required this.engine,
    this.ringTimeout = CallConstants.ringTimeout,
    this.restartDelay = CallConstants.iceRestartDelay,
    DateTime Function()? clock,
    String Function()? idGenerator,
  })  : _clock = clock ?? DateTime.now,
        _newId = idGenerator ?? (() => const Uuid().v4());

  final String myUid;
  final CallSignalingGateway gateway;
  final CallEngine engine;
  final Duration ringTimeout;

  /// مدة الانتظار بعد الانقطاع قبل طلب ICE restart (المتصل فقط).
  final Duration restartDelay;
  final DateTime Function() _clock;
  final String Function() _newId;

  final _out = StreamController<CallSnapshot>.broadcast();
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _ringTimer;
  Timer? _restartTimer;
  int _restartAttempts = 0;
  bool _answeredSinceRequest = false; // وصل جواب آخر offer: ننتظر ICE بدل إعادة الطلب
  int _pendingRestartSeq = 0; // المتصل: آخر offer أرسله وينتظر جوابه
  int _appliedAnswerSeq = 0; // المتصل: آخر answer طُبّق
  int _handledRestartSeq = 0; // المستقبِل: آخر offer أُجيب عليه
  CallSnapshot _snap = const CallSnapshot();

  CallSnapshot get snapshot => _snap;
  Stream<CallSnapshot> get snapshots => _out.stream;

  bool get _isCaller => _snap.session?.callerId == myUid;

  /// اتصال صادر. يعيد false إن تُجوهل الطلب (مكالمة جارية/اتصال بالنفس) أو فشل المحرّك
  /// (مثل رفض إذن الميكروفون) أو فشل إنشاء المكالمة في السحابة.
  Future<bool> startCall(String calleeId, CallType type) async {
    if (_snap.phase != CallPhase.idle || calleeId == myUid) return false;
    final String offer;
    try {
      offer = await engine.createOffer(type);
    } catch (_) {
      await engine.close();
      return false;
    }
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
    try {
      await gateway.createCall(session);
    } catch (_) {
      _apply(CallEvent.failed);
      try {
        await _cleanup();
      } catch (_) {}
      return false;
    }
    _subs.add(gateway.watchCall(session.id).listen(_onRemoteSession));
    _subs.add(gateway.watchCandidates(session.id, CallConstants.calleeSide).listen(engine.addRemoteCandidate));
    _ringTimer = Timer(ringTimeout, () => _onTimeout(session.id));
    return true;
  }

  /// استقبال مكالمة واردة (من incomingCalls). يتجاهلها إن كنت مشغولًا.
  Future<void> onIncoming(CallSession session) async {
    if (session.calleeId != myUid) return;
    // مكالمة معلّقة بحالة ringing منذ مدة (المتصل أغلق تطبيقه قبل تسجيل الفوات): لا ترنّ، وتُعلَّم فائتة.
    if (_clock().difference(session.createdAt) > ringTimeout + CallConstants.staleGrace) {
      try {
        await gateway.updateState(session.id, CallState.missed);
      } catch (_) {}
      return;
    }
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
    final String answer;
    try {
      answer = await engine.acceptOffer(s.offerSdp!, s.type);
    } catch (_) {
      // تعذّر تجهيز الوسائط (مثل رفض الميكروفون): نرفض المكالمة بدل تركها عالقة.
      _apply(CallEvent.failed);
      await gateway.updateState(s.id, CallState.rejected);
      await _cleanup();
      return;
    }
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

  /// يعيد المتحكم إلى idle بعد عرض نتيجة مكالمة منتهية، فتصبح مكالمة جديدة ممكنة.
  /// لا أثر له قبل الانتهاء.
  void acknowledgeEnded() {
    if (_snap.phase != CallPhase.ended) return;
    _emit(const CallSnapshot());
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
        if (_snap.reconnecting) _emit(_snap.copyWith(reconnecting: false));
        _restartTimer?.cancel();
        _restartAttempts = 0;
        _answeredSinceRequest = false;
      } else if (c == EngineConnection.disconnected) {
        // انقطاع بعد الاتصال فقط؛ قبله يبقى «جارٍ الربط». الفشل النهائي يأتي من المحرّك بعد المهلة.
        if (_snap.phase == CallPhase.connected && !_snap.reconnecting) _emit(_snap.copyWith(reconnecting: true));
        // المتصل وحده يبادر بإعادة التفاوض (يمنع تعارض offer من الطرفين).
        if (_snap.phase == CallPhase.connected && _isCaller) _scheduleRestart(s.id);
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
        _handleRestart(s);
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

  // ── ICE restart ──

  void _scheduleRestart(String callId) {
    _restartTimer?.cancel();
    _restartTimer = Timer(restartDelay, () {
      // عاد الاتصال أو انتهت المكالمة خلال الانتظار: لا حاجة.
      if (_snap.session?.id != callId || !_snap.reconnecting) return;
      if (_answeredSinceRequest) return; // أُجيب على آخر offer: ننتظر نتيجة ICE
      unawaited(_requestRestart(callId));
    });
  }

  Future<void> _requestRestart(String callId) async {
    if (_restartAttempts >= CallConstants.maxIceRestarts) return;
    _restartAttempts++;
    _answeredSinceRequest = false; // قبل الإرسال: الجواب قد يصل قبل عودة await
    try {
      final offer = await engine.createRestartOffer();
      final seq = ++_pendingRestartSeq;
      await gateway.requestRestart(callId, seq, offer);
    } catch (_) {
      // فشل المحاولة لا ينهي المكالمة: المحرّك يحسم الفشل بعد المهلة، وتُعاد المحاولة أدناه.
    }
    // لم يعد الاتصال ولا يزال في المحاولات بقية: نعيد الجدولة.
    if (_restartAttempts < CallConstants.maxIceRestarts && _snap.session?.id == callId && _snap.reconnecting) {
      _scheduleRestart(callId);
    }
  }

  /// يعالج حقول إعادة التفاوض في مستند المكالمة (أثناء المكالمة المتصلة فقط).
  void _handleRestart(CallSession s) {
    if (_snap.phase != CallPhase.connected) return;
    if (_isCaller) {
      final answer = s.restartAnswerSdp;
      // يطابق آخر offer أرسلناه فقط (جواب متأخر لمحاولة سابقة يُتجاهل) ولا يُطبَّق مرتين.
      if (answer != null && _pendingRestartSeq > _appliedAnswerSeq && s.restartAnswerSeq == _pendingRestartSeq) {
        _appliedAnswerSeq = _pendingRestartSeq;
        _answeredSinceRequest = true;
        unawaited(_applyRestartAnswer(answer));
      }
    } else {
      final offer = s.restartOfferSdp;
      if (offer != null && s.restartSeq > _handledRestartSeq) {
        _handledRestartSeq = s.restartSeq;
        unawaited(_answerRestart(s.id, s.restartSeq, offer));
      }
    }
  }

  Future<void> _applyRestartAnswer(String answer) async {
    try {
      await engine.setRemoteAnswer(answer);
    } catch (_) {}
  }

  Future<void> _answerRestart(String callId, int seq, String offer) async {
    try {
      final answer = await engine.acceptRestartOffer(offer);
      await gateway.answerRestart(callId, seq, answer);
    } catch (_) {}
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
    _emit(_snap.copyWith(
      phase: t.phase,
      reason: t.reason == CallEndReason.none ? null : t.reason,
      session: session,
      // أي مرحلة غير «متصلة» تُنهي حالة إعادة الاتصال.
      reconnecting: t.phase == CallPhase.connected ? null : false,
    ));
  }

  void _emit(CallSnapshot s) {
    _snap = s;
    if (!_out.isClosed) _out.add(s);
  }

  Future<void> _cleanup() async {
    _ringTimer?.cancel();
    _restartTimer?.cancel();
    _restartAttempts = 0;
    _pendingRestartSeq = 0;
    _appliedAnswerSeq = 0;
    _handledRestartSeq = 0;
    // نسخة: الإلغاء ينتظر، وقد تُضاف اشتراكات أو يُستدعى التنظيف ثانية أثناءه.
    final subs = List<StreamSubscription<dynamic>>.of(_subs);
    _subs.clear();
    for (final s in subs) {
      await s.cancel();
    }
    final id = _snap.session?.id;
    await engine.close();
    if (id != null && _isCaller) {
      await gateway.deleteCandidates(id);
    }
  }
}

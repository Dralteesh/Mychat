import '../../domain/call_log.dart';
import '../../domain/conversation_ids.dart';
import '../../domain/entities/call.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/repositories/chat_local_store.dart';
import 'call_controller.dart';
import 'call_state_machine.dart';

/// يسجّل نتيجة كل مكالمة في محادثتها كرسالة نظام محلية، عند انتهائها فقط.
/// يتتبع لحظة الاتصال الفعلي لحساب المدة.
class CallLogService {
  CallLogService({required this.myUid, required ChatLocalStore store, DateTime Function()? clock})
      : _store = store,
        _clock = clock ?? DateTime.now;

  final String myUid;
  final ChatLocalStore _store;
  final DateTime Function() _clock;

  CallPhase _prev = CallPhase.idle;
  String? _sessionId;
  DateTime? _connectedAt;

  /// يُستدعى مع كل لقطة من `CallController.snapshots`.
  Future<void> onSnapshot(CallSnapshot s) async {
    final session = s.session;
    if (session?.id != _sessionId) {
      _sessionId = session?.id;
      _connectedAt = null;
    }
    if (s.phase == CallPhase.connected) _connectedAt ??= _clock();

    final justEnded = s.phase == CallPhase.ended && _prev != CallPhase.ended;
    _prev = s.phase;
    if (!justEnded || session == null) return;

    final connectedAt = _connectedAt;
    _connectedAt = null;
    final now = _clock();
    final entry = resolve(
      outgoing: session.callerId == myUid,
      type: session.type,
      reason: s.reason,
      talkTime: connectedAt == null ? null : now.difference(connectedAt),
    );
    try {
      await _record(session, entry, now);
    } catch (_) {
      // التسجيل ثانوي: فشله لا يجوز أن يؤثر على المكالمة.
    }
  }

  /// منطق خالص: نتيجة المكالمة من منظور هذا الجهاز.
  /// إن اتصلت الوسائط فهي مكتملة أيًّا كان من أنهاها، وإلا يحدد السبب النتيجة.
  static CallLogEntry resolve({
    required bool outgoing,
    required CallType type,
    required CallEndReason reason,
    Duration? talkTime,
  }) {
    if (talkTime != null) {
      return CallLogEntry(outgoing: outgoing, type: type, outcome: CallLogOutcome.completed, durationSeconds: talkTime.inSeconds);
    }
    final outcome = switch (reason) {
      CallEndReason.rejected => CallLogOutcome.declined,
      CallEndReason.failed => CallLogOutcome.failed,
      // لا رد، أو أُلغيت قبل الرد، أو أنهاها المتصل قبل ردي: كلها فائتة.
      _ => CallLogOutcome.missed,
    };
    return CallLogEntry(outgoing: outgoing, type: type, outcome: outcome);
  }

  Future<void> _record(CallSession session, CallLogEntry entry, DateTime at) async {
    final peer = peerOf(session);
    final conversationId = ConversationIds.direct(myUid, peer);
    await _store.upsertConversation(id: conversationId, kind: ConversationKind.direct, memberIds: [myUid, peer]);
    await _store.insertMessageIfAbsent(
      Message(
        id: CallLogEntry.messageId(session.id),
        conversationId: conversationId,
        senderId: session.callerId,
        type: MessageType.call,
        createdAt: at,
        body: entry.encode(),
        // read: لا تدخل صندوق الصادر (pending) ولا تُرسل إشعار قراءة للسحابة.
        status: MessageStatus.read,
      ),
      // الفائتة الواردة فقط تُحسب غير مقروءة.
      incoming: !entry.outgoing && entry.outcome == CallLogOutcome.missed,
    );
  }

  /// الطرف الآخر في المكالمة.
  String peerOf(CallSession s) => s.callerId == myUid ? s.calleeId : s.callerId;
}

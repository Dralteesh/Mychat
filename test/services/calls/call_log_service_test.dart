import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/call_log.dart';
import 'package:mychat/domain/conversation_ids.dart';
import 'package:mychat/domain/entities/call.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/services/calls/call_controller.dart';
import 'package:mychat/services/calls/call_log_service.dart';
import 'package:mychat/services/calls/call_state_machine.dart';

import '../../helpers/fakes.dart';

void main() {
  late FakeChatLocalStore store;
  late CallLogService log;
  late DateTime now;
  final conv = ConversationIds.direct('me', 'bob');

  CallSession session({required bool outgoing, CallType type = CallType.audio}) => CallSession(
        id: 'c1',
        callerId: outgoing ? 'me' : 'bob',
        calleeId: outgoing ? 'bob' : 'me',
        type: type,
        state: CallState.ringing,
        createdAt: DateTime(2026),
      );

  CallSnapshot snap(CallPhase p, CallSession s, [CallEndReason r = CallEndReason.none]) =>
      CallSnapshot(phase: p, session: s, reason: r);

  setUp(() {
    store = FakeChatLocalStore();
    now = DateTime(2026, 1, 1, 12);
    log = CallLogService(myUid: 'me', store: store, clock: () => now);
  });

  group('resolve', () {
    CallLogEntry r(CallEndReason reason, {bool outgoing = true, Duration? talk}) =>
        CallLogService.resolve(outgoing: outgoing, type: CallType.audio, reason: reason, talkTime: talk);

    test('اتصلت الوسائط = مكتملة بالمدة أيًّا كان السبب', () {
      expect(r(CallEndReason.hangup, talk: const Duration(seconds: 65)),
          const CallLogEntry(outgoing: true, type: CallType.audio, outcome: CallLogOutcome.completed, durationSeconds: 65));
      expect(r(CallEndReason.remoteEnded, talk: const Duration(seconds: 3)).outcome, CallLogOutcome.completed);
    });

    test('بلا اتصال: الرفض والفشل لهما نتيجتهما والباقي فائتة', () {
      expect(r(CallEndReason.rejected).outcome, CallLogOutcome.declined);
      expect(r(CallEndReason.failed).outcome, CallLogOutcome.failed);
      expect(r(CallEndReason.missed).outcome, CallLogOutcome.missed);
      expect(r(CallEndReason.hangup).outcome, CallLogOutcome.missed);
      expect(r(CallEndReason.remoteEnded, outgoing: false).outcome, CallLogOutcome.missed);
    });
  });

  test('مكالمة صادرة مكتملة: تُسجَّل بالمدة ولا تزيد غير المقروء', () async {
    final s = session(outgoing: true);
    await log.onSnapshot(snap(CallPhase.outgoingRinging, s));
    await log.onSnapshot(snap(CallPhase.connected, s));
    now = now.add(const Duration(seconds: 83));
    await log.onSnapshot(snap(CallPhase.ended, s, CallEndReason.hangup));

    final m = store.messages['call-c1']!;
    expect(m.type.name, 'call');
    expect(m.conversationId, conv);
    expect(m.senderId, 'me');
    expect(m.status, MessageStatus.read, reason: 'لا تدخل الصندوق الصادر');
    expect(CallLogEntry.decode(m.body),
        const CallLogEntry(outgoing: true, type: CallType.audio, outcome: CallLogOutcome.completed, durationSeconds: 83));
    expect(await store.pendingOutbox(), isEmpty);
    expect((await store.getConversation(conv))!.unreadCount, 0);
  });

  test('واردة فائتة: تُحسب غير مقروءة والمرسل هو المتصل', () async {
    final s = session(outgoing: false);
    await log.onSnapshot(snap(CallPhase.incomingRinging, s));
    await log.onSnapshot(snap(CallPhase.ended, s, CallEndReason.missed));

    final m = store.messages['call-c1']!;
    expect(m.senderId, 'bob');
    expect(CallLogEntry.decode(m.body)!.outcome, CallLogOutcome.missed);
    expect((await store.getConversation(conv))!.unreadCount, 1);
  });

  test('واردة رفضتُها: لا تزيد غير المقروء', () async {
    final s = session(outgoing: false);
    await log.onSnapshot(snap(CallPhase.incomingRinging, s));
    await log.onSnapshot(snap(CallPhase.ended, s, CallEndReason.rejected));
    expect(CallLogEntry.decode(store.messages['call-c1']!.body)!.outcome, CallLogOutcome.declined);
    expect((await store.getConversation(conv))!.unreadCount, 0);
  });

  test('لقطات ended المكررة لا تسجّل مرتين', () async {
    final s = session(outgoing: true);
    await log.onSnapshot(snap(CallPhase.outgoingRinging, s));
    await log.onSnapshot(snap(CallPhase.ended, s, CallEndReason.missed));
    await log.onSnapshot(snap(CallPhase.ended, s, CallEndReason.missed));
    expect(store.messages.length, 1);
  });

  test('مكالمة ثانية بعد الأولى لا ترث مدتها', () async {
    final a = session(outgoing: true);
    await log.onSnapshot(snap(CallPhase.connected, a));
    now = now.add(const Duration(seconds: 30));
    await log.onSnapshot(snap(CallPhase.ended, a, CallEndReason.hangup));
    await log.onSnapshot(snap(CallPhase.idle, a));

    final b = CallSession(
        id: 'c2', callerId: 'me', calleeId: 'bob', type: CallType.video, state: CallState.ringing, createdAt: DateTime(2026));
    await log.onSnapshot(snap(CallPhase.outgoingRinging, b));
    await log.onSnapshot(snap(CallPhase.ended, b, CallEndReason.missed));
    final e = CallLogEntry.decode(store.messages['call-c2']!.body)!;
    expect(e.outcome, CallLogOutcome.missed);
    expect(e.durationSeconds, 0);
    expect(e.type, CallType.video);
  });
}

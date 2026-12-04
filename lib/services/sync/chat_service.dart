import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../domain/conversation_ids.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/chat_local_store.dart';
import 'sync_engine.dart';

/// عمليات المستخدم على المحادثات: تكتب محليًا أولًا (pending) ثم تحرّك المزامن.
class ChatService {
  ChatService({
    required this.myUid,
    required ChatLocalStore store,
    required SyncEngine engine,
    String Function()? newId,
    DateTime Function()? now,
  })  : _store = store,
        _engine = engine,
        _newId = newId ?? (() => const Uuid().v4()),
        _now = now ?? DateTime.now;

  static const maxTextLength = 4000;

  final String myUid;
  final ChatLocalStore _store;
  final SyncEngine _engine;
  final String Function() _newId;
  final DateTime Function() _now;

  /// يعيد الرسالة المحفوظة، أو null إن كان النص فارغًا/أطول من الحد.
  Future<Message?> sendText(String conversationId, String text) async {
    final body = text.trim();
    if (body.isEmpty || body.runes.length > maxTextLength) return null;

    final message = Message(
      id: _newId(),
      conversationId: conversationId,
      senderId: myUid,
      type: MessageType.text,
      createdAt: _now(),
      body: body,
    );
    await _store.insertMessageIfAbsent(message, incoming: false);
    unawaited(_engine.flushOutbox());
    return message;
  }

  /// إعادة محاولة رسالة failed.
  Future<void> retry(String messageId) async {
    final ok = await _store.transition(messageId, MessageStatus.pending, resetRetries: true);
    if (ok) unawaited(_engine.flushOutbox());
  }

  /// يفتح (وينشئ محليًا) محادثة فردية مع [other] ويعيد معرّفها.
  Future<String> openDirect(AppUser other) async {
    final id = ConversationIds.direct(myUid, other.uid);
    await _store.upsertUser(other);
    await _store.upsertConversation(id: id, kind: ConversationKind.direct, memberIds: [myUid, other.uid]);
    return id;
  }
}

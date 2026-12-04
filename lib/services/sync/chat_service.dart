import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../domain/conversation_ids.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/entities/user.dart';
import '../../domain/media_rules.dart';
import '../../domain/repositories/chat_local_store.dart';
import '../media/local_files.dart';
import 'sync_engine.dart';

/// عمليات المستخدم على المحادثات: تكتب محليًا أولًا (pending) ثم تحرّك المزامن.
class ChatService {
  ChatService({
    required this.myUid,
    required ChatLocalStore store,
    required SyncEngine engine,
    LocalFiles? files,
    String Function()? newId,
    DateTime Function()? now,
  })  : _store = store,
        _engine = engine,
        _files = files,
        _newId = newId ?? (() => const Uuid().v4()),
        _now = now ?? DateTime.now;

  static const maxTextLength = 4000;

  final String myUid;
  final ChatLocalStore _store;
  final SyncEngine _engine;
  final LocalFiles? _files;
  final String Function() _newId;
  final DateTime Function() _now;

  /// يعيد الرسالة المحفوظة، أو null إن كان النص فارغًا/أطول من الحد.
  Future<Message?> sendText(String conversationId, String text, {String? replyToId}) async {
    final body = text.trim();
    if (body.isEmpty || body.runes.length > maxTextLength) return null;

    final message = Message(
      id: _newId(),
      conversationId: conversationId,
      senderId: myUid,
      type: MessageType.text,
      createdAt: _now(),
      body: body,
      replyToId: replyToId,
    );
    await _store.insertMessageIfAbsent(message, incoming: false);
    unawaited(_engine.flushOutbox());
    return message;
  }

  /// يرسل ملفًا (صورة/فيديو/صوت/ملف). [sourcePath] مؤقت من المنتقي أو المسجّل، فيُنسخ إلى مجلد
  /// دائم أولًا كي تنجح إعادة المحاولة لاحقًا. يعيد null إن لم يكن الملف صالحًا (فارغ/كبير/غير موجود).
  Future<Message?> sendFile(
    String conversationId, {
    required String sourcePath,
    required MessageType type,
    String? fileName,
    String? mimeType,
    int? durationMs,
    int? width,
    int? height,
    String caption = '',
    String? replyToId,
  }) async {
    final files = _files;
    if (files == null || !MediaRules.isMedia(type)) return null;
    final text = caption.trim();
    if (text.runes.length > MediaRules.maxCaptionLength) return null;
    if (!await files.exists(sourcePath)) return null;
    final size = await files.length(sourcePath);
    if (size <= 0 || size > MediaRules.maxBytes) return null;

    final persisted = await files.persist(sourcePath, name: fileName);
    final messageId = _newId();
    final message = Message(
      id: messageId,
      conversationId: conversationId,
      senderId: myUid,
      type: type,
      createdAt: _now(),
      body: text,
      replyToId: replyToId,
      attachments: [
        Attachment(
          id: _newId(),
          messageId: messageId,
          type: type,
          localPath: persisted,
          mimeType: mimeType ?? MediaRules.mimeFromPath(fileName ?? sourcePath),
          sizeBytes: size,
          durationMs: durationMs,
          width: width,
          height: height,
          fileName: type == MessageType.file ? MediaRules.safeFileName(fileName ?? sourcePath) : null,
        ),
      ],
    );
    await _store.insertMessageIfAbsent(message, incoming: false);
    unawaited(_engine.flushOutbox());
    return message;
  }

  /// يرسل موقعًا. يعيد null إن كانت الإحداثيات غير صالحة.
  Future<Message?> sendLocation(String conversationId, double lat, double lng, {String? replyToId}) async {
    if (!MediaRules.isValidLocation(lat, lng)) return null;
    final messageId = _newId();
    final message = Message(
      id: messageId,
      conversationId: conversationId,
      senderId: myUid,
      type: MessageType.location,
      createdAt: _now(),
      body: '',
      replyToId: replyToId,
      attachments: [
        Attachment(id: _newId(), messageId: messageId, type: MessageType.location, latitude: lat, longitude: lng),
      ],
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

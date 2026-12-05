import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/entities/attachment.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/message_status.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/chat_local_store.dart';
import 'database.dart';

class DriftChatLocalStore implements ChatLocalStore {
  DriftChatLocalStore(this._db);

  final AppDatabase _db;

  // ── التحويلات ──

  static DateTime? _d(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);

  static Attachment _attachment(AttachmentRow r) => Attachment(
        id: r.id,
        messageId: r.messageId,
        type: MessageType.fromName(r.type),
        localPath: r.localPath,
        remoteUrl: r.remoteUrl,
        mimeType: r.mimeType,
        sizeBytes: r.sizeBytes,
        durationMs: r.durationMs,
        width: r.width,
        height: r.height,
        latitude: r.latitude,
        longitude: r.longitude,
        fileKey: r.fileKey,
        fileName: r.fileName,
      );

  static Message _message(MessageRow r, [List<Attachment> attachments = const []]) => Message(
        id: r.id,
        conversationId: r.conversationId,
        senderId: r.senderId,
        type: MessageType.fromName(r.type),
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
        body: r.body,
        replyToId: r.replyToId,
        attachments: attachments,
        status: MessageStatus.fromName(r.status),
        transport: Transport.fromName(r.transport),
        sentAt: _d(r.sentAt),
        deliveredAt: _d(r.deliveredAt),
        readAt: _d(r.readAt),
        hopCount: r.hopCount,
        retryCount: r.retryCount,
      );

  static Conversation _conversation(ConversationRow r, MessageRow? last) => Conversation(
        id: r.id,
        kind: r.kind == ConversationKind.group.name ? ConversationKind.group : ConversationKind.direct,
        memberIds: (jsonDecode(r.memberIds) as List).cast<String>(),
        adminIds: (jsonDecode(r.adminIds) as List).cast<String>(),
        title: r.title,
        photoUrl: r.photoUrl,
        lastMessage: last == null ? null : _message(last),
        unreadCount: r.unreadCount,
        isMuted: r.isMuted,
        pinnedAt: r.pinnedAt == 0 ? null : DateTime.fromMillisecondsSinceEpoch(r.pinnedAt),
        isArchived: r.isArchived,
        updatedAt: r.updatedAt == 0 ? null : DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
      );

  static AppUser _user(UserRow r) => AppUser(
        uid: r.uid,
        displayName: r.displayName,
        phone: r.phone,
        publicKey: r.publicKey,
        photoUrl: r.photoUrl,
        about: r.about,
        lastSeen: _d(r.lastSeen),
      );

  // ── المراقبة ──

  @override
  Stream<List<Conversation>> watchConversations() {
    final conv = _db.conversationsTable;
    final msg = _db.messagesTable;
    final q = _db.select(conv).join([
      leftOuterJoin(msg, msg.id.equalsExp(conv.lastMessageId)),
    ])
      ..orderBy([OrderingTerm.desc(conv.updatedAt)]);
    return q.watch().map(
          (rows) => rows.map((r) => _conversation(r.readTable(conv), r.readTableOrNull(msg))).toList(),
        );
  }

  @override
  Stream<List<Message>> watchCallLogs({int limit = 200}) {
    final q = _db.select(_db.messagesTable)
      ..where((m) => m.type.equals(MessageType.call.name))
      ..orderBy([(m) => OrderingTerm.desc(m.createdAt)])
      ..limit(limit);
    return q.watch().map((rows) => rows.map(_message).toList());
  }

  @override
  Stream<List<Message>> watchMessages(String conversationId) {
    final msg = _db.messagesTable;
    final att = _db.attachmentsTable;
    final q = _db.select(msg).join([
      leftOuterJoin(att, att.messageId.equalsExp(msg.id)),
    ])
      ..where(msg.conversationId.equals(conversationId))
      ..orderBy([OrderingTerm.asc(msg.createdAt)]);
    return q.watch().map((rows) {
      // الصف الواحد لكل مرفق: نجمعها بالترتيب مع الحفاظ على ترتيب الرسائل.
      final order = <String>[];
      final messages = <String, MessageRow>{};
      final atts = <String, List<Attachment>>{};
      for (final r in rows) {
        final m = r.readTable(msg);
        if (!messages.containsKey(m.id)) {
          order.add(m.id);
          messages[m.id] = m;
          atts[m.id] = [];
        }
        final a = r.readTableOrNull(att);
        if (a != null) atts[m.id]!.add(_attachment(a));
      }
      return [for (final id in order) _message(messages[id]!, atts[id]!)];
    });
  }

  @override
  Stream<AppUser?> watchUser(String uid) {
    final q = _db.select(_db.usersTable)..where((t) => t.uid.equals(uid));
    return q.watchSingleOrNull().map((r) => r == null ? null : _user(r));
  }

  // ── المحادثات والمستخدمون ──

  @override
  Future<Conversation?> getConversation(String id) async {
    final r = await (_db.select(_db.conversationsTable)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (r == null) return null;
    final last = r.lastMessageId == null ? null : await _messageRow(r.lastMessageId!);
    return _conversation(r, last);
  }

  @override
  Future<void> upsertConversation({
    required String id,
    required ConversationKind kind,
    required List<String> memberIds,
    List<String> adminIds = const [],
    String? title,
  }) async {
    await _db.into(_db.conversationsTable).insert(
          ConversationsTableCompanion.insert(
            id: id,
            kind: kind.name,
            memberIds: jsonEncode(memberIds),
            adminIds: Value(jsonEncode(adminIds)),
            title: Value(title),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  @override
  Future<void> updateGroupInfo(String id, {required String title, required List<String> memberIds, required List<String> adminIds}) async {
    await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(id))).write(
      ConversationsTableCompanion(
        title: Value(title),
        memberIds: Value(jsonEncode(memberIds)),
        adminIds: Value(jsonEncode(adminIds)),
      ),
    );
  }

  @override
  Future<void> deleteConversation(String id) async {
    await _db.transaction(() async {
      // وقت الحذف = الأكبر بين الآن وأحدث رسالة (لتفادي انحراف ساعة الطرف الآخر).
      final newest = await (_db.select(_db.messagesTable)
            ..where((t) => t.conversationId.equals(id))
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
            ..limit(1))
          .getSingleOrNull();
      final now = DateTime.now().millisecondsSinceEpoch;
      final clearedAt = newest != null && newest.createdAt > now ? newest.createdAt : now;
      await _db.into(_db.clearedChatsTable).insertOnConflictUpdate(
            ClearedChatsTableCompanion.insert(conversationId: id, clearedAt: clearedAt),
          );
      final msgIds = _db.selectOnly(_db.messagesTable)
        ..addColumns([_db.messagesTable.id])
        ..where(_db.messagesTable.conversationId.equals(id));
      await (_db.delete(_db.attachmentsTable)..where((t) => t.messageId.isInQuery(msgIds))).go();
      await (_db.delete(_db.messagesTable)..where((t) => t.conversationId.equals(id))).go();
      await (_db.delete(_db.draftsTable)..where((t) => t.conversationId.equals(id))).go();
      await (_db.delete(_db.conversationsTable)..where((t) => t.id.equals(id))).go();
    });
  }

  @override
  Future<void> deleteMessage(String id) async {
    await _db.transaction(() async {
      final row = await _messageRow(id);
      await _db.into(_db.deletedMessagesTable).insertOnConflictUpdate(
            DeletedMessagesTableCompanion.insert(id: id, deletedAt: DateTime.now().millisecondsSinceEpoch),
          );
      if (row == null) return;
      await (_db.delete(_db.attachmentsTable)..where((t) => t.messageId.equals(id))).go();
      await (_db.delete(_db.messagesTable)..where((t) => t.id.equals(id))).go();
      final conv = await (_db.select(_db.conversationsTable)..where((t) => t.id.equals(row.conversationId))).getSingleOrNull();
      if (conv != null && conv.lastMessageId == id) {
        final prev = await (_db.select(_db.messagesTable)
              ..where((t) => t.conversationId.equals(conv.id))
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
              ..limit(1))
            .getSingleOrNull();
        await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(conv.id))).write(
          ConversationsTableCompanion(lastMessageId: Value(prev?.id)),
        );
      }
    });
  }

  @override
  Future<AppUser?> getUser(String uid) async {
    final r = await (_db.select(_db.usersTable)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    return r == null ? null : _user(r);
  }

  @override
  Future<void> upsertUser(AppUser u) => _db.into(_db.usersTable).insertOnConflictUpdate(
        UsersTableCompanion.insert(
          uid: u.uid,
          displayName: u.displayName,
          phone: u.phone,
          publicKey: u.publicKey,
          photoUrl: Value(u.photoUrl),
          about: Value(u.about),
          lastSeen: Value(u.lastSeen?.millisecondsSinceEpoch),
        ),
      );

  // ── الرسائل ──

  Future<MessageRow?> _messageRow(String id) =>
      (_db.select(_db.messagesTable)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<Attachment>> _attachmentsOf(String messageId) async {
    final rows = await (_db.select(_db.attachmentsTable)..where((t) => t.messageId.equals(messageId))).get();
    return rows.map(_attachment).toList();
  }

  @override
  Future<void> setMuted(String conversationId, bool muted) async {
    await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(conversationId)))
        .write(ConversationsTableCompanion(isMuted: Value(muted)));
  }

  @override
  Future<void> setPinned(String conversationId, bool pinned, {DateTime? at}) async {
    final ms = pinned ? (at ?? DateTime.now()).millisecondsSinceEpoch : 0;
    await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(conversationId)))
        .write(ConversationsTableCompanion(pinnedAt: Value(ms)));
  }

  @override
  Future<void> setArchived(String conversationId, bool archived) async {
    await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(conversationId)))
        .write(ConversationsTableCompanion(isArchived: Value(archived)));
  }

  @override
  Future<Message?> getMessage(String id) async {
    final r = await _messageRow(id);
    return r == null ? null : _message(r, await _attachmentsOf(id));
  }

  @override
  Future<void> updateAttachment(String id, {String? localPath, String? remoteUrl, String? fileKey}) async {
    await (_db.update(_db.attachmentsTable)..where((t) => t.id.equals(id))).write(
      AttachmentsTableCompanion(
        localPath: localPath == null ? const Value.absent() : Value(localPath),
        remoteUrl: remoteUrl == null ? const Value.absent() : Value(remoteUrl),
        fileKey: fileKey == null ? const Value.absent() : Value(fileKey),
      ),
    );
  }

  @override
  Future<bool> insertMessageIfAbsent(Message m, {required bool incoming}) {
    return _db.transaction(() async {
      if (await _messageRow(m.id) != null) return false;
      // حُذفت محليًا سابقًا (رسالة بعينها أو محادثة كاملة حتى وقت معيّن): لا تعد.
      final tomb = await (_db.select(_db.deletedMessagesTable)..where((t) => t.id.equals(m.id))).getSingleOrNull();
      if (tomb != null) return false;
      final cleared =
          await (_db.select(_db.clearedChatsTable)..where((t) => t.conversationId.equals(m.conversationId))).getSingleOrNull();
      if (cleared != null && m.createdAt.millisecondsSinceEpoch <= cleared.clearedAt) return false;

      await _db.into(_db.messagesTable).insert(
            MessagesTableCompanion.insert(
              id: m.id,
              conversationId: m.conversationId,
              senderId: m.senderId,
              type: m.type.name,
              createdAt: m.createdAt.millisecondsSinceEpoch,
              body: Value(m.body),
              replyToId: Value(m.replyToId),
              status: Value(m.status.name),
              transport: Value(m.transport.name),
              sentAt: Value(m.sentAt?.millisecondsSinceEpoch),
              deliveredAt: Value(m.deliveredAt?.millisecondsSinceEpoch),
              readAt: Value(m.readAt?.millisecondsSinceEpoch),
              hopCount: Value(m.hopCount),
              retryCount: Value(m.retryCount),
            ),
          );
      for (final a in m.attachments) {
        await _db.into(_db.attachmentsTable).insert(
              AttachmentsTableCompanion.insert(
                id: a.id,
                messageId: m.id,
                type: a.type.name,
                localPath: Value(a.localPath),
                remoteUrl: Value(a.remoteUrl),
                mimeType: Value(a.mimeType),
                sizeBytes: Value(a.sizeBytes),
                durationMs: Value(a.durationMs),
                width: Value(a.width),
                height: Value(a.height),
                latitude: Value(a.latitude),
                longitude: Value(a.longitude),
                fileKey: Value(a.fileKey),
                fileName: Value(a.fileName),
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }

      final conv =
          await (_db.select(_db.conversationsTable)..where((t) => t.id.equals(m.conversationId))).getSingleOrNull();
      if (conv != null) {
        final ms = m.createdAt.millisecondsSinceEpoch;
        final newest = ms >= conv.updatedAt;
        await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(conv.id))).write(
          ConversationsTableCompanion(
            lastMessageId: newest ? Value(m.id) : const Value.absent(),
            updatedAt: newest ? Value(ms) : const Value.absent(),
            unreadCount: incoming ? Value(conv.unreadCount + 1) : const Value.absent(),
          ),
        );
      }
      return true;
    });
  }

  @override
  Future<List<Message>> pendingOutbox() async {
    final rows = await (_db.select(_db.messagesTable)
          ..where((t) => t.status.equals(MessageStatus.pending.name))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return [for (final r in rows) _message(r, await _attachmentsOf(r.id))];
  }

  @override
  Future<bool> transition(String id, MessageStatus next, {DateTime? at, bool resetRetries = false}) {
    return _db.transaction(() async {
      final r = await _messageRow(id);
      if (r == null) return false;
      if (!MessageStatus.fromName(r.status).canTransitionTo(next)) return false;

      final ms = (at ?? DateTime.now()).millisecondsSinceEpoch;
      await (_db.update(_db.messagesTable)..where((t) => t.id.equals(id))).write(
        MessagesTableCompanion(
          status: Value(next.name),
          sentAt: next == MessageStatus.sent ? Value(ms) : const Value.absent(),
          deliveredAt: next == MessageStatus.delivered ? Value(ms) : const Value.absent(),
          readAt: next == MessageStatus.read ? Value(ms) : const Value.absent(),
          retryCount: resetRetries ? const Value(0) : const Value.absent(),
        ),
      );
      return true;
    });
  }

  @override
  Future<int> bumpRetry(String id) {
    return _db.transaction(() async {
      final r = await _messageRow(id);
      if (r == null) return 0;
      final n = r.retryCount + 1;
      await (_db.update(_db.messagesTable)..where((t) => t.id.equals(id)))
          .write(MessagesTableCompanion(retryCount: Value(n)));
      return n;
    });
  }

  @override
  Future<List<String>> markIncomingRead(String conversationId, String myUid, DateTime at) {
    return _db.transaction(() async {
      final unread = await (_db.select(_db.messagesTable)
            ..where((t) =>
                t.conversationId.equals(conversationId) &
                t.senderId.equals(myUid).not() &
                t.status.equals(MessageStatus.read.name).not()))
          .get();
      final ids = unread.map((r) => r.id).toList();
      if (ids.isNotEmpty) {
        await (_db.update(_db.messagesTable)..where((t) => t.id.isIn(ids))).write(
          MessagesTableCompanion(
            status: Value(MessageStatus.read.name),
            readAt: Value(at.millisecondsSinceEpoch),
          ),
        );
      }
      await (_db.update(_db.conversationsTable)..where((t) => t.id.equals(conversationId)))
          .write(const ConversationsTableCompanion(unreadCount: Value(0)));
      return ids;
    });
  }
}

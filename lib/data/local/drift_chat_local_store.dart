import 'dart:convert';

import 'package:drift/drift.dart';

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

  static Message _message(MessageRow r) => Message(
        id: r.id,
        conversationId: r.conversationId,
        senderId: r.senderId,
        type: MessageType.fromName(r.type),
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
        body: r.body,
        replyToId: r.replyToId,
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
        title: r.title,
        photoUrl: r.photoUrl,
        lastMessage: last == null ? null : _message(last),
        unreadCount: r.unreadCount,
        isMuted: r.isMuted,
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
  Stream<List<Message>> watchMessages(String conversationId) {
    final q = _db.select(_db.messagesTable)
      ..where((t) => t.conversationId.equals(conversationId))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    return q.watch().map((rows) => rows.map(_message).toList());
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
    String? title,
  }) async {
    await _db.into(_db.conversationsTable).insert(
          ConversationsTableCompanion.insert(
            id: id,
            kind: kind.name,
            memberIds: jsonEncode(memberIds),
            title: Value(title),
          ),
          mode: InsertMode.insertOrIgnore,
        );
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

  @override
  Future<Message?> getMessage(String id) async {
    final r = await _messageRow(id);
    return r == null ? null : _message(r);
  }

  @override
  Future<bool> insertMessageIfAbsent(Message m, {required bool incoming}) {
    return _db.transaction(() async {
      if (await _messageRow(m.id) != null) return false;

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
    return rows.map(_message).toList();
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

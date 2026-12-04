import 'package:drift/drift.dart';

part 'database.g.dart'; // يُولَّد: dart run build_runner build

@DataClassName('UserRow')
class UsersTable extends Table {
  @override
  String get tableName => 'users';
  TextColumn get uid => text()();
  TextColumn get displayName => text()();
  TextColumn get phone => text()();
  TextColumn get publicKey => text()();
  TextColumn get photoUrl => text().nullable()();
  TextColumn get about => text().withDefault(const Constant(''))();
  IntColumn get lastSeen => integer().nullable()(); // epoch ms
  @override
  Set<Column> get primaryKey => {uid};
}

@DataClassName('ConversationRow')
class ConversationsTable extends Table {
  @override
  String get tableName => 'conversations';
  TextColumn get id => text()();
  TextColumn get kind => text()(); // direct | group
  TextColumn get memberIds => text()(); // JSON array
  TextColumn get title => text().nullable()();
  TextColumn get photoUrl => text().nullable()();
  TextColumn get lastMessageId => text().nullable()();
  IntColumn get unreadCount => integer().withDefault(const Constant(0))();
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// الجدول نفسه هو الـOutbox: الرسائل ذات status = pending/failed تنتظر الإرسال.
@TableIndex(name: 'idx_messages_conv_time', columns: {#conversationId, #createdAt})
@TableIndex(name: 'idx_messages_status', columns: {#status})
@DataClassName('MessageRow')
class MessagesTable extends Table {
  @override
  String get tableName => 'messages';
  TextColumn get id => text()(); // UUID من العميل = مفتاح منع التكرار
  TextColumn get conversationId => text().references(ConversationsTable, #id)();
  TextColumn get senderId => text()();
  TextColumn get type => text()();
  TextColumn get body => text().nullable()();
  TextColumn get replyToId => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get transport => text().withDefault(const Constant('internet'))();
  IntColumn get createdAt => integer()();
  IntColumn get sentAt => integer().nullable()();
  IntColumn get deliveredAt => integer().nullable()();
  IntColumn get readAt => integer().nullable()();
  IntColumn get hopCount => integer().withDefault(const Constant(0))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AttachmentRow')
class AttachmentsTable extends Table {
  @override
  String get tableName => 'attachments';
  TextColumn get id => text()();
  TextColumn get messageId => text().references(MessagesTable, #id, onDelete: KeyAction.cascade)();
  TextColumn get type => text()();
  TextColumn get localPath => text().nullable()();
  TextColumn get remoteUrl => text().nullable()();
  TextColumn get mimeType => text().nullable()();
  IntColumn get sizeBytes => integer().nullable()();
  IntColumn get durationMs => integer().nullable()();
  IntColumn get width => integer().nullable()();
  IntColumn get height => integer().nullable()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get fileKey => text().nullable()();
  TextColumn get fileName => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class DraftsTable extends Table {
  @override
  String get tableName => 'drafts';
  TextColumn get conversationId => text().references(ConversationsTable, #id, onDelete: KeyAction.cascade)();
  TextColumn get text_ => text().named('text')();
  TextColumn get replyToId => text().nullable()();
  IntColumn get updatedAt => integer()();
  @override
  Set<Column> get primaryKey => {conversationId};
}

/// طابور التخزين والتمرير (store-and-forward) للرسائل المارّة عبر هذا الجهاز كوسيط.
/// المحتوى مغلّف ومشفّر؛ الوسيط لا يستطيع قراءته.
class MeshRelayQueueTable extends Table {
  @override
  String get tableName => 'mesh_relay_queue';
  TextColumn get messageId => text()();
  TextColumn get recipientId => text()();
  BlobColumn get envelope => blob()(); // الظرف المشفّر كما استُلم
  IntColumn get ttl => integer()(); // القفزات المتبقية
  IntColumn get receivedAt => integer()();
  IntColumn get expiresAt => integer()();
  @override
  Set<Column> get primaryKey => {messageId};
}

/// معرّفات رسائل شوهدت سابقًا (لمنع التكرار وحلقات التمرير).
class SeenMessagesTable extends Table {
  @override
  String get tableName => 'seen_messages';
  TextColumn get messageId => text()();
  IntColumn get seenAt => integer()();
  @override
  Set<Column> get primaryKey => {messageId};
}

@DriftDatabase(tables: [
  UsersTable,
  ConversationsTable,
  MessagesTable,
  AttachmentsTable,
  DraftsTable,
  MeshRelayQueueTable,
  SeenMessagesTable,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          // v2 (المرحلة 4): اسم الملف الأصلي للمرفقات.
          if (from < 2) await m.addColumn(attachmentsTable, attachmentsTable.fileName);
        },
        beforeOpen: (details) async => customStatement('PRAGMA foreign_keys = ON'),
      );
}

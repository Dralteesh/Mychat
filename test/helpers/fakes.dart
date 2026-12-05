import 'dart:async';
import 'dart:typed_data';

import 'package:mychat/domain/entities/attachment.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/group_rules.dart';
import 'package:mychat/domain/repositories/chat_local_store.dart';
import 'package:mychat/domain/repositories/group_gateway.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/domain/repositories/user_directory.dart';
import 'package:mychat/services/crypto/message_cipher.dart';
import 'package:mychat/services/media/blob_storage.dart';
import 'package:mychat/services/media/file_cipher.dart';
import 'package:mychat/services/media/local_files.dart';

/// تخزين في الذاكرة يحاكي سلوك DriftChatLocalStore.
class FakeChatLocalStore implements ChatLocalStore {
  final messages = <String, Message>{};
  final convs = <String, _Conv>{};
  final users = <String, AppUser>{};
  final mutedIds = <String>{};
  final pinned = <String, DateTime>{};
  final archived = <String>{};
  final deletedIds = <String>{};
  final clearedAt = <String, int>{};

  @override
  Future<void> setPinned(String conversationId, bool pinned, {DateTime? at}) async {
    if (pinned) {
      this.pinned[conversationId] = at ?? DateTime.now();
    } else {
      this.pinned.remove(conversationId);
    }
  }

  @override
  Future<void> setArchived(String conversationId, bool archived) async {
    if (archived) {
      this.archived.add(conversationId);
    } else {
      this.archived.remove(conversationId);
    }
  }

  @override
  Future<void> setMuted(String conversationId, bool muted) async {
    muted ? mutedIds.add(conversationId) : mutedIds.remove(conversationId);
  }

  @override
  Stream<List<Conversation>> watchConversations() => const Stream.empty();
  @override
  Stream<List<Message>> watchMessages(String conversationId) => const Stream.empty();
  @override
  Stream<AppUser?> watchUser(String uid) => const Stream.empty();
  @override
  Stream<List<Message>> watchCallLogs({int limit = 200}) => const Stream.empty();

  Conversation? _toConv(_Conv c) => Conversation(
        id: c.id,
        kind: c.kind,
        memberIds: c.members,
        adminIds: c.admins,
        title: c.title,
        lastMessage: c.lastId == null ? null : messages[c.lastId],
        unreadCount: c.unread,
        isMuted: mutedIds.contains(c.id),
        pinnedAt: pinned[c.id],
        isArchived: archived.contains(c.id),
      );

  @override
  Future<Conversation?> getConversation(String id) async => convs[id] == null ? null : _toConv(convs[id]!);

  @override
  Future<void> upsertConversation({
    required String id,
    required ConversationKind kind,
    required List<String> memberIds,
    List<String> adminIds = const [],
    String? title,
  }) async {
    convs.putIfAbsent(id, () => _Conv(id, kind, memberIds)
      ..admins = adminIds
      ..title = title);
  }

  @override
  Future<void> updateGroupInfo(String id, {required String title, required List<String> memberIds, required List<String> adminIds}) async {
    final c = convs[id];
    if (c == null) return;
    c.title = title;
    c.members = memberIds;
    c.admins = adminIds;
  }

  @override
  Future<void> deleteConversation(String id) async {
    final newest = messages.values.where((m) => m.conversationId == id).map((m) => m.createdAt.millisecondsSinceEpoch).fold<int>(0, (a, b) => a > b ? a : b);
    final now = DateTime.now().millisecondsSinceEpoch;
    clearedAt[id] = newest > now ? newest : now;
    convs.remove(id);
    messages.removeWhere((_, m) => m.conversationId == id);
  }

  @override
  Future<void> deleteMessage(String id) async {
    deletedIds.add(id);
    final m = messages.remove(id);
    if (m == null) return;
    final c = convs[m.conversationId];
    if (c != null && c.lastId == id) {
      final rest = messages.values.where((x) => x.conversationId == m.conversationId).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      c.lastId = rest.isEmpty ? null : rest.last.id;
    }
  }

  @override
  Future<AppUser?> getUser(String uid) async => users[uid];

  @override
  Future<void> upsertUser(AppUser user) async => users[user.uid] = user;

  @override
  Future<Message?> getMessage(String id) async => messages[id];

  @override
  Future<bool> insertMessageIfAbsent(Message m, {required bool incoming}) async {
    if (messages.containsKey(m.id) || deletedIds.contains(m.id)) return false;
    final cl = clearedAt[m.conversationId];
    if (cl != null && m.createdAt.millisecondsSinceEpoch <= cl) return false;
    messages[m.id] = m;
    final c = convs[m.conversationId];
    if (c != null) {
      final ms = m.createdAt.millisecondsSinceEpoch;
      if (ms >= c.updatedAt) {
        c.lastId = m.id;
        c.updatedAt = ms;
      }
      if (incoming) c.unread++;
    }
    return true;
  }

  @override
  Future<void> updateAttachment(String id, {String? localPath, String? remoteUrl, String? fileKey}) async {
    for (final m in messages.values.toList()) {
      if (m.attachments.any((a) => a.id == id)) {
        messages[m.id] = m.copyWith(
          attachments: [for (final a in m.attachments) a.id == id ? a.copyWith(localPath: localPath, remoteUrl: remoteUrl, fileKey: fileKey) : a],
        );
      }
    }
  }

  @override
  Future<List<Message>> pendingOutbox() async =>
      (messages.values.where((m) => m.status == MessageStatus.pending).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt)));

  @override
  Future<bool> transition(String id, MessageStatus next, {DateTime? at, bool resetRetries = false}) async {
    final m = messages[id];
    if (m == null || !m.status.canTransitionTo(next)) return false;
    final t = at ?? DateTime.now();
    messages[id] = m.copyWith(
      status: next,
      sentAt: next == MessageStatus.sent ? t : null,
      deliveredAt: next == MessageStatus.delivered ? t : null,
      readAt: next == MessageStatus.read ? t : null,
      retryCount: resetRetries ? 0 : null,
    );
    return true;
  }

  @override
  Future<int> bumpRetry(String id) async {
    final m = messages[id];
    if (m == null) return 0;
    messages[id] = m.copyWith(retryCount: m.retryCount + 1);
    return m.retryCount + 1;
  }

  @override
  Future<List<String>> markIncomingRead(String conversationId, String myUid, DateTime at) async {
    final ids = <String>[];
    for (final m in messages.values.toList()) {
      if (m.conversationId == conversationId && m.senderId != myUid && m.status != MessageStatus.read) {
        messages[m.id] = m.copyWith(status: MessageStatus.read, readAt: at);
        ids.add(m.id);
      }
    }
    convs[conversationId]?.unread = 0;
    return ids;
  }
}

class _Conv {
  _Conv(this.id, this.kind, this.members);
  final String id;
  final ConversationKind kind;
  List<String> members;
  List<String> admins = const [];
  String? title;
  String? lastId;
  int updatedAt = 0;
  int unread = 0;
}

class FakeUserDirectory implements UserDirectory {
  final byUid = <String, AppUser>{};
  bool offline = false;

  @override
  Future<AppUser?> fetch(String uid) async {
    if (offline) throw Exception('offline');
    return byUid[uid];
  }

  @override
  Future<AppUser?> findByPhone(String phoneE164) async {
    if (offline) throw Exception('offline');
    for (final u in byUid.values) {
      if (u.phone == phoneE164) return u;
    }
    return null;
  }
}

class FakeRemote implements RemoteChatGateway {
  final sent = <RemoteMessage>[];

  /// معرّفات الرسائل التي أُرسلت بعلم isGroup.
  final groupSends = <String>[];
  final acks = <({String conv, List<String> ids, String uid, bool read})>[];

  /// يُرمى عند كل sendMessage ما دام غير null.
  Object? sendError;

  /// أخطاء بحسب معرّف المحادثة (لاختبار العزل بين المحادثات).
  final errorByConversation = <String, Object>{};

  final convController = StreamController<List<RemoteConversation>>.broadcast();
  final msgControllers = <String, StreamController<List<RemoteMessage>>>{};

  @override
  Stream<List<RemoteConversation>> watchConversations(String uid) => convController.stream;

  @override
  Stream<List<RemoteMessage>> watchMessages(String conversationId) =>
      (msgControllers[conversationId] ??= StreamController<List<RemoteMessage>>.broadcast()).stream;

  @override
  Future<void> sendMessage(RemoteMessage m, {required List<String> memberIds, bool isGroup = false}) async {
    final e = errorByConversation[m.conversationId] ?? sendError;
    if (e != null) throw e;
    sent.add(m);
    if (isGroup) groupSends.add(m.id);
  }

  @override
  Future<void> ack({
    required String conversationId,
    required List<String> messageIds,
    required String uid,
    required bool read,
  }) async {
    acks.add((conv: conversationId, ids: messageIds, uid: uid, read: read));
  }
}

/// تشفير وهمي قابل للعكس يتحقق من اتجاه المفاتيح مثل crypto_box.
class FakeCipher implements MessageCipher {
  FakeCipher(this.myKey);
  final String myKey;

  @override
  Future<EncryptedPayload> encrypt({required String plaintext, required String recipientPublicKey}) async =>
      EncryptedPayload(ciphertext: '$myKey->$recipientPublicKey|$plaintext', nonce: 'n');

  @override
  Future<String> decrypt({required EncryptedPayload payload, required String senderPublicKey}) async {
    final prefix = '$senderPublicKey->$myKey|';
    if (!payload.ciphertext.startsWith(prefix)) throw Exception('bad key');
    return payload.ciphertext.substring(prefix.length);
  }
}

/// نظام ملفات في الذاكرة.
class FakeLocalFiles implements LocalFiles {
  final files = <String, Uint8List>{};
  var _n = 0;

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<int> length(String path) async => files[path]!.length;

  @override
  Future<Uint8List> read(String path) async => files[path]!;

  @override
  Future<String> save(String name, Uint8List bytes) async {
    final path = '/saved/${_n++}_$name';
    files[path] = bytes;
    return path;
  }

  @override
  Future<String> persist(String sourcePath, {String? name}) async {
    final path = '/media/${_n++}_${name ?? 'f'}';
    files[path] = files[sourcePath]!;
    return path;
  }
}

/// تشفير ملفات وهمي قابل للعكس: المفتاح 'k' + رقم، والبايتات مسبوقة بالمفتاح.
class FakeFileCipher implements FileCipher {
  var _n = 0;

  @override
  Future<EncryptedFile> encrypt(Uint8List plain) async {
    final key = 'k${_n++}';
    return EncryptedFile(bytes: Uint8List.fromList([...key.codeUnits, 0, ...plain]), key: key);
  }

  @override
  Future<Uint8List> decrypt(Uint8List encrypted, {required String key}) async {
    final sep = encrypted.indexOf(0);
    if (sep < 0 || String.fromCharCodes(encrypted.sublist(0, sep)) != key) {
      throw const FormatException('bad key');
    }
    return Uint8List.fromList(encrypted.sublist(sep + 1));
  }
}

class FakeBlobStorage implements BlobStorage {
  final blobs = <String, Uint8List>{};
  Object? uploadError;
  var uploads = 0;

  @override
  Future<void> upload(String path, Uint8List bytes) async {
    if (uploadError != null) throw uploadError!;
    uploads++;
    blobs[path] = bytes;
  }

  @override
  Future<Uint8List> download(String path) async {
    final b = blobs[path];
    if (b == null) throw const BlobNotFound();
    return b;
  }
}

class FakeGroupGateway implements GroupGateway {
  final calls = <String>[];
  final states = <String, GroupState>{};
  Object? error;

  @override
  Future<void> create(String id, GroupState state, {required String createdBy}) async {
    if (error != null) throw error!;
    calls.add('create:$id:$createdBy');
    states[id] = state;
  }

  @override
  Future<void> update(String id, GroupState state) async {
    if (error != null) throw error!;
    calls.add('update:$id');
    states[id] = state;
  }

  @override
  Future<void> delete(String id) async {
    if (error != null) throw error!;
    calls.add('delete:$id');
    states.remove(id);
  }
}

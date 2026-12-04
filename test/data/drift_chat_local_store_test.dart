import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/drift_chat_local_store.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/entities/user.dart';

/// يتطلب مكتبة sqlite3 على الجهاز المضيف ومولّد Drift (build_runner) كما في CI.
void main() {
  late AppDatabase db;
  late DriftChatLocalStore store;

  Message msg(String id, int minute, {String sender = 'me', MessageStatus status = MessageStatus.pending}) => Message(
        id: id,
        conversationId: 'a_b',
        senderId: sender,
        type: MessageType.text,
        createdAt: DateTime(2026, 1, 1, 10, minute),
        body: 'نص $id',
        status: status,
      );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftChatLocalStore(db);
    await store.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);
  });

  tearDown(() => db.close());

  test('إدراج مرة واحدة فقط (منع التكرار)', () async {
    expect(await store.insertMessageIfAbsent(msg('m1', 1), incoming: false), isTrue);
    expect(await store.insertMessageIfAbsent(msg('m1', 1), incoming: false), isFalse);
    expect((await store.getMessage('m1'))!.body, 'نص m1');
  });

  test('آخر رسالة بالأحدث لا بترتيب الوصول، والوارد يزيد غير المقروء', () async {
    await store.insertMessageIfAbsent(msg('new', 5, sender: 'b', status: MessageStatus.delivered), incoming: true);
    await store.insertMessageIfAbsent(msg('old', 1, sender: 'b', status: MessageStatus.delivered), incoming: true);
    final c = (await store.getConversation('a_b'))!;
    expect(c.lastMessage!.id, 'new');
    expect(c.unreadCount, 2);
  });

  test('الصادر لا يزيد غير المقروء', () async {
    await store.insertMessageIfAbsent(msg('m1', 1), incoming: false);
    expect((await store.getConversation('a_b'))!.unreadCount, 0);
  });

  test('pendingOutbox مرتبة من الأقدم وللـpending فقط', () async {
    await store.insertMessageIfAbsent(msg('m2', 2), incoming: false);
    await store.insertMessageIfAbsent(msg('m1', 1), incoming: false);
    await store.insertMessageIfAbsent(msg('m3', 3, status: MessageStatus.sent), incoming: false);
    expect((await store.pendingOutbox()).map((m) => m.id), ['m1', 'm2']);
  });

  test('transition يحترم الانتقالات المسموحة ويسجّل الوقت', () async {
    await store.insertMessageIfAbsent(msg('m1', 1), incoming: false);
    final t = DateTime(2026, 1, 1, 11);
    expect(await store.transition('m1', MessageStatus.sent, at: t), isTrue);
    expect((await store.getMessage('m1'))!.sentAt, t);
    expect(await store.transition('m1', MessageStatus.pending), isFalse);
    expect(await store.transition('m1', MessageStatus.read, at: t), isTrue);
    expect(await store.transition('m1', MessageStatus.delivered), isFalse);
    expect(await store.transition('nope', MessageStatus.sent), isFalse);
  });

  test('failed ← pending يصفّر المحاولات', () async {
    await store.insertMessageIfAbsent(msg('m1', 1), incoming: false);
    expect(await store.bumpRetry('m1'), 1);
    expect(await store.bumpRetry('m1'), 2);
    await store.transition('m1', MessageStatus.failed);
    await store.transition('m1', MessageStatus.pending, resetRetries: true);
    expect((await store.getMessage('m1'))!.retryCount, 0);
  });

  test('markIncomingRead يعيد المعرّفات ويصفّر العدّاد ولا يمس الصادر', () async {
    await store.insertMessageIfAbsent(msg('in1', 1, sender: 'b', status: MessageStatus.delivered), incoming: true);
    await store.insertMessageIfAbsent(msg('out1', 2), incoming: false);
    final ids = await store.markIncomingRead('a_b', 'me', DateTime(2026, 1, 1, 12));
    expect(ids, ['in1']);
    expect((await store.getMessage('in1'))!.status, MessageStatus.read);
    expect((await store.getMessage('out1'))!.status, MessageStatus.pending);
    expect((await store.getConversation('a_b'))!.unreadCount, 0);
    expect(await store.markIncomingRead('a_b', 'me', DateTime(2026)), isEmpty);
  });

  test('upsertUser يحدّث المفتاح العام', () async {
    await store.upsertUser(const AppUser(uid: 'b', displayName: 'ب', phone: '+1', publicKey: 'k1'));
    await store.upsertUser(const AppUser(uid: 'b', displayName: 'ب', phone: '+1', publicKey: 'k2'));
    expect((await store.getUser('b'))!.publicKey, 'k2');
  });

  test('watchConversations تعيد البثّ عند تغيّر حالة آخر رسالة', () async {
    await store.insertMessageIfAbsent(msg('m1', 1), incoming: false);
    final stream = store.watchConversations();
    final expectation = expectLater(
      stream.map((l) => l.single.lastMessage!.status),
      emitsInOrder([MessageStatus.pending, MessageStatus.sent]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await store.transition('m1', MessageStatus.sent);
    await expectation;
  });
}

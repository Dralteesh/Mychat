import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/data/local/database.dart';
import 'package:mychat/data/local/database_wipe.dart';
import 'package:mychat/data/local/drift_chat_local_store.dart';
import 'package:mychat/domain/entities/attachment.dart';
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

  test('سجل المكالمات: رسائل المكالمات فقط من كل المحادثات، الأحدث أولًا', () async {
    await store.upsertConversation(id: 'a_c', kind: ConversationKind.direct, memberIds: ['a', 'c']);
    Message call(String id, String conv, int minute) => Message(
          id: id,
          conversationId: conv,
          senderId: 'me',
          type: MessageType.call,
          createdAt: DateTime(2026, 1, 1, 10, minute),
          body: 'v1:out:audio:completed:30',
          status: MessageStatus.read,
        );
    await store.insertMessageIfAbsent(call('call-1', 'a_b', 1), incoming: false);
    await store.insertMessageIfAbsent(msg('m1', 2), incoming: false);
    await store.insertMessageIfAbsent(call('call-2', 'a_c', 3), incoming: false);

    final logs = await store.watchCallLogs().first;
    expect(logs.map((m) => m.id), ['call-2', 'call-1']);
    expect(logs.every((m) => m.type == MessageType.call), isTrue);
  });

  test('مسح كل الجداول يترك القاعدة فارغة وصالحة للاستعمال', () async {
    await store.insertMessageIfAbsent(msg('m1', 1), incoming: true);
    await store.upsertUser(const AppUser(uid: 'b', displayName: 'ب', phone: '+1', publicKey: 'k'));
    await clearAllTables(db);

    expect(await store.getMessage('m1'), isNull);
    expect(await store.getConversation('a_b'), isNull);
    expect(await store.getUser('b'), isNull);
    await store.upsertConversation(id: 'a_b', kind: ConversationKind.direct, memberIds: ['a', 'b']);
    expect(await store.getConversation('a_b'), isNotNull);
  });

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
  Message mediaMsg(String id, int minute, List<Attachment> atts, {MessageType type = MessageType.image}) => Message(
        id: id,
        conversationId: 'a_b',
        senderId: 'me',
        type: type,
        createdAt: DateTime(2026, 1, 1, 10, minute),
        body: '',
        attachments: atts,
      );

  group('المرفقات', () {
    test('تُحفظ مع الرسالة وتُقرأ بكل حقولها عبر getMessage وpendingOutbox', () async {
      await store.insertMessageIfAbsent(
        mediaMsg('m1', 1, const [
          Attachment(
            id: 'a1',
            messageId: 'm1',
            type: MessageType.file,
            localPath: '/media/x.pdf',
            mimeType: 'application/pdf',
            sizeBytes: 99,
            fileName: 'تقرير.pdf',
          ),
        ], type: MessageType.file),
        incoming: false,
      );
      final a = (await store.getMessage('m1'))!.attachments.single;
      expect(a.fileName, 'تقرير.pdf');
      expect(a.localPath, '/media/x.pdf');
      expect(a.sizeBytes, 99);
      expect((await store.pendingOutbox()).single.attachments.single.id, 'a1');
    });

    test('الموقع: الإحداثيات تُحفظ كما هي', () async {
      await store.insertMessageIfAbsent(
        mediaMsg('m2', 1, const [Attachment(id: 'l1', messageId: 'm2', type: MessageType.location, latitude: 24.7136, longitude: 46.6753)],
            type: MessageType.location),
        incoming: false,
      );
      final a = (await store.getMessage('m2'))!.attachments.single;
      expect(a.latitude, 24.7136);
      expect(a.longitude, 46.6753);
    });

    test('updateAttachment يحدّث الحقول المعطاة فقط', () async {
      await store.insertMessageIfAbsent(
        mediaMsg('m3', 1, const [Attachment(id: 'a3', messageId: 'm3', type: MessageType.image, localPath: '/p.jpg')]),
        incoming: false,
      );
      await store.updateAttachment('a3', remoteUrl: 'attachments/a_b/m3/a3', fileKey: 'KEY');
      var a = (await store.getMessage('m3'))!.attachments.single;
      expect(a.localPath, '/p.jpg');
      expect(a.remoteUrl, 'attachments/a_b/m3/a3');
      expect(a.fileKey, 'KEY');

      await store.updateAttachment('a3', localPath: '/q.jpg');
      a = (await store.getMessage('m3'))!.attachments.single;
      expect(a.localPath, '/q.jpg');
      expect(a.fileKey, 'KEY');
    });

    test('إدراج الرسالة مرتين لا يكرّر المرفقات', () async {
      final m = mediaMsg('m4', 1, const [Attachment(id: 'a4', messageId: 'm4', type: MessageType.image)]);
      await store.insertMessageIfAbsent(m, incoming: false);
      expect(await store.insertMessageIfAbsent(m, incoming: false), isFalse);
      expect((await store.getMessage('m4'))!.attachments, hasLength(1));
    });

    test('watchMessages: ترتيب زمني، رسالة بمرفقين، ورسالة بلا مرفقات، وتتحدث عند تغيّر المرفق', () async {
      await store.insertMessageIfAbsent(msg('t1', 1), incoming: false);
      await store.insertMessageIfAbsent(
        mediaMsg('m5', 2, const [
          Attachment(id: 'x1', messageId: 'm5', type: MessageType.image),
          Attachment(id: 'x2', messageId: 'm5', type: MessageType.image),
        ]),
        incoming: false,
      );
      final first = await store.watchMessages('a_b').first;
      expect(first.map((m) => m.id), ['t1', 'm5']);
      expect(first[0].attachments, isEmpty);
      expect(first[1].attachments.map((a) => a.id).toSet(), {'x1', 'x2'});

      final expectation = expectLater(
        store.watchMessages('a_b').map((l) => l.last.attachments.where((a) => a.id == 'x1').single.localPath),
        emitsInOrder([null, '/done.jpg']),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await store.updateAttachment('x1', localPath: '/done.jpg');
      await expectation;
    });
  });

  test('المجموعات: حفظ المشرفين وتحديث المعلومات والحذف مع الرسائل', () async {
    await store.upsertConversation(
        id: 'g1', kind: ConversationKind.group, memberIds: ['a', 'b', 'c'], adminIds: ['a'], title: 'فريق');
    var c = (await store.getConversation('g1'))!;
    expect(c.adminIds, ['a']);
    expect(c.title, 'فريق');

    await store.updateGroupInfo('g1', title: 'جديد', memberIds: ['b', 'c'], adminIds: ['b']);
    c = (await store.getConversation('g1'))!;
    expect(c.title, 'جديد');
    expect(c.memberIds, ['b', 'c']);
    expect(c.adminIds, ['b']);

    await store.insertMessageIfAbsent(
      Message(
        id: 'gm1',
        conversationId: 'g1',
        senderId: 'b',
        type: MessageType.text,
        createdAt: DateTime(2026, 1, 1),
        body: 'x',
      ),
      incoming: true,
    );
    await store.deleteConversation('g1');
    expect(await store.getConversation('g1'), isNull);
    expect(await store.getMessage('gm1'), isNull);
    expect(await store.getConversation('a_b'), isNotNull);
  });

  test('setMuted يكتم ويلغي الكتم دون مساس ببقية الحقول، ومعرّف مجهول لا يفعل شيئًا', () async {
    await store.insertMessageIfAbsent(msg('m1', 1, sender: 'b'), incoming: true);
    expect((await store.getConversation('a_b'))!.isMuted, isFalse);

    await store.setMuted('a_b', true);
    var c = (await store.getConversation('a_b'))!;
    expect(c.isMuted, isTrue);
    expect(c.unreadCount, 1);
    expect(c.lastMessage!.id, 'm1');

    await store.setMuted('a_b', false);
    expect((await store.getConversation('a_b'))!.isMuted, isFalse);

    await store.setMuted('nope', true); // لا يرمي
    expect(await store.getConversation('nope'), isNull);
  });
}


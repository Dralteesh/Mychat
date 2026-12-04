import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/conversation_ids.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/services/sync/chat_service.dart';
import 'package:mychat/services/sync/peer_resolver.dart';
import 'package:mychat/services/sync/sync_engine.dart';

import '../helpers/fakes.dart';

const me = 'me';
const bob = 'bob';
const carol = 'carol';
final convBob = ConversationIds.direct(me, bob);
final convCarol = ConversationIds.direct(me, carol);

AppUser user(String uid, String key) => AppUser(uid: uid, displayName: uid, phone: '+1$uid', publicKey: key);

void main() {
  late FakeChatLocalStore store;
  late FakeRemote remote;
  late FakeUserDirectory dir;
  late SyncEngine engine;
  late DateTime clock;
  var idCounter = 0;

  setUp(() async {
    store = FakeChatLocalStore();
    remote = FakeRemote();
    dir = FakeUserDirectory()
      ..byUid[bob] = user(bob, 'pkBob')
      ..byUid[carol] = user(carol, 'pkCarol');
    clock = DateTime(2026, 1, 1, 12);
    idCounter = 0;
    engine = SyncEngine(
      myUid: me,
      store: store,
      remote: remote,
      peers: PeerResolver(store, dir),
      cipher: FakeCipher('pkMe'),
      now: () => clock,
    );
    await store.upsertConversation(id: convBob, kind: ConversationKind.direct, memberIds: [me, bob]);
    await store.upsertConversation(id: convCarol, kind: ConversationKind.direct, memberIds: [me, carol]);
  });

  tearDown(() => engine.dispose());

  Message pending(String id, String conv, int minute, {String body = 'hi'}) => Message(
        id: id,
        conversationId: conv,
        senderId: me,
        type: MessageType.text,
        createdAt: DateTime(2026, 1, 1, 11, minute),
        body: body,
      );

  RemoteMessage incoming(String id, {String conv = '', String body = 'hello', String from = bob, int minute = 0, String key = 'pkBob'}) =>
      RemoteMessage(
        id: id,
        conversationId: conv.isEmpty ? convBob : conv,
        senderId: from,
        type: 'text',
        ciphertext: '$key->pkMe|$body',
        nonce: 'n',
        createdAt: DateTime(2026, 1, 1, 11, minute),
      );

  group('الصادر', () {
    test('يرسل pending مشفّرة ويجعلها sent', () async {
      await store.insertMessageIfAbsent(pending('m1', convBob, 1, body: 'سلام'), incoming: false);
      await engine.flushOutbox();

      expect(remote.sent.single.ciphertext, 'pkMe->pkBob|سلام');
      expect(remote.sent.single.senderId, me);
      final m = store.messages['m1']!;
      expect(m.status, MessageStatus.sent);
      expect(m.sentAt, clock);
    });

    test('فشل مؤقت: تبقى pending ويزيد retryCount ثم تنجح لاحقًا', () async {
      await store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false);
      remote.sendError = Exception('timeout');
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.pending);
      expect(store.messages['m1']!.retryCount, 1);

      remote.sendError = null;
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('الفشل المؤقت يوقف المحادثة (حفظ الترتيب) دون إيقاف غيرها', () async {
      await store.insertMessageIfAbsent(pending('b1', convBob, 1), incoming: false);
      await store.insertMessageIfAbsent(pending('b2', convBob, 2), incoming: false);
      await store.insertMessageIfAbsent(pending('c1', convCarol, 3), incoming: false);
      remote.errorByConversation[convBob] = Exception('timeout');
      await engine.flushOutbox();

      expect(store.messages['b1']!.status, MessageStatus.pending);
      expect(store.messages['b2']!.status, MessageStatus.pending);
      expect(store.messages['b2']!.retryCount, 0); // لم تُحاوَل
      expect(store.messages['c1']!.status, MessageStatus.sent);
    });

    test('الإرسال بالترتيب من الأقدم', () async {
      await store.insertMessageIfAbsent(pending('b2', convBob, 2), incoming: false);
      await store.insertMessageIfAbsent(pending('b1', convBob, 1), incoming: false);
      await engine.flushOutbox();
      expect(remote.sent.map((m) => m.id), ['b1', 'b2']);
    });

    test('فشل دائم من السحابة يجعلها failed', () async {
      await store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false);
      remote.sendError = const PermanentSendFailure('permission-denied');
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.failed);
    });

    test('مستلم بلا مفتاح عام: failed', () async {
      dir.byUid[bob] = user(bob, '');
      await store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false);
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.failed);
      expect(remote.sent, isEmpty);
    });

    test('مستلم غير معروف محليًا ودون اتصال: تبقى pending', () async {
      dir.offline = true;
      await store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false);
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.pending);
      expect(remote.sent, isEmpty);
    });

    test('مستلم مخزّن محليًا يُرسَل له دون اتصال بالدليل', () async {
      await store.upsertUser(user(bob, 'pkBob'));
      dir.offline = true;
      await store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false);
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('نداءان متزامنان لا يرسلان الرسالة مرتين', () async {
      await store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false);
      await Future.wait([engine.flushOutbox(), engine.flushOutbox()]);
      expect(remote.sent.length, 1);
    });
  });

  group('الوارد', () {
    test('رسالة جديدة: تُفك وتُحفظ delivered وتُرسل إشعار استلام', () async {
      await engine.handleRemoteMessage(incoming('r1', body: 'مرحبًا'));
      final m = store.messages['r1']!;
      expect(m.body, 'مرحبًا');
      expect(m.status, MessageStatus.delivered);
      expect(m.deliveredAt, clock);
      expect((await store.getConversation(convBob))!.unreadCount, 1);
      expect(remote.acks.single.read, isFalse);
      expect(remote.acks.single.ids, ['r1']);
    });

    test('التكرار يُتجاهل دون إشعار ثانٍ', () async {
      await engine.handleRemoteMessage(incoming('r1'));
      await engine.handleRemoteMessage(incoming('r1'));
      expect(store.messages.length, 1);
      expect(remote.acks.length, 1);
      expect((await store.getConversation(convBob))!.unreadCount, 1);
    });

    test('تعذّر فك التشفير: تُحفظ بنص null', () async {
      await engine.handleRemoteMessage(incoming('r1', key: 'wrongKey'));
      expect(store.messages['r1']!.body, isNull);
      expect(remote.acks.length, 1);
    });

    test('تغيّر مفتاح المرسل: يُحدَّث من الدليل ثم تُفك', () async {
      await store.upsertUser(user(bob, 'oldKey')); // كاش قديم
      await engine.handleRemoteMessage(incoming('r1', body: 'جديد', key: 'pkBob'));
      expect(store.messages['r1']!.body, 'جديد');
      expect(store.users[bob]!.publicKey, 'pkBob');
    });

    test('فشل شبكة أثناء جلب مفتاح المرسل: لا تُحفظ لتُعاد لاحقًا', () async {
      dir.offline = true;
      await engine.handleRemoteMessage(incoming('r1'));
      expect(store.messages, isEmpty);
      dir.offline = false;
      await engine.handleRemoteMessage(incoming('r1'));
      expect(store.messages['r1']!.body, 'hello');
    });

    test('المحادثة المفتوحة: تُعلَّم مقروءة فورًا', () async {
      engine.setActiveConversation(convBob);
      await engine.handleRemoteMessage(incoming('r1'));
      expect(store.messages['r1']!.status, MessageStatus.read);
      expect((await store.getConversation(convBob))!.unreadCount, 0);
      expect(remote.acks.map((a) => a.read), [false, true]);
    });

    test('غير النصية تُتجاهل (المرحلة 4)', () async {
      await engine.handleRemoteMessage(RemoteMessage(
        id: 'img',
        conversationId: convBob,
        senderId: bob,
        type: 'image',
        ciphertext: 'x',
        nonce: 'n',
        createdAt: DateTime(2026),
      ));
      expect(store.messages, isEmpty);
    });

    test('markRead يُشعر بالمقروء مرة واحدة فقط', () async {
      await engine.handleRemoteMessage(incoming('r1'));
      await engine.handleRemoteMessage(incoming('r2', minute: 1));
      await engine.markRead(convBob);
      final readAck = remote.acks.where((a) => a.read).single;
      expect(readAck.ids.toSet(), {'r1', 'r2'});
      await engine.markRead(convBob);
      expect(remote.acks.where((a) => a.read).length, 1);
    });
  });

  group('إشعارات رسائلي', () {
    RemoteMessage mineRemote({Set<String> delivered = const {}, Set<String> read = const {}}) => RemoteMessage(
          id: 'm1',
          conversationId: convBob,
          senderId: me,
          type: 'text',
          ciphertext: 'x',
          nonce: 'n',
          createdAt: DateTime(2026),
          deliveredTo: delivered,
          readBy: read,
        );

    setUp(() => store.insertMessageIfAbsent(pending('m1', convBob, 1), incoming: false));

    test('ظهورها في السحابة يجعلها sent حتى لو انتهت مهلة الإرسال', () async {
      await engine.handleRemoteMessage(mineRemote());
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('deliveredTo ثم readBy', () async {
      await engine.handleRemoteMessage(mineRemote(delivered: {bob}));
      expect(store.messages['m1']!.status, MessageStatus.delivered);
      await engine.handleRemoteMessage(mineRemote(delivered: {bob}, read: {bob}));
      expect(store.messages['m1']!.status, MessageStatus.read);
    });

    test('لا رجوع لحالة أدنى', () async {
      await engine.handleRemoteMessage(mineRemote(delivered: {bob}, read: {bob}));
      await engine.handleRemoteMessage(mineRemote(delivered: {bob}));
      expect(store.messages['m1']!.status, MessageStatus.read);
    });

    test('إشعاراتي أنا لا تُحتسب', () async {
      await engine.handleRemoteMessage(mineRemote(delivered: {me}, read: {me}));
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('رسالة لي غير موجودة محليًا تُتجاهل', () async {
      await engine.handleRemoteMessage(RemoteMessage(
        id: 'other',
        conversationId: convBob,
        senderId: me,
        type: 'text',
        ciphertext: 'x',
        nonce: 'n',
        createdAt: DateTime(2026),
      ));
      expect(store.messages.containsKey('other'), isFalse);
    });
  });

  group('تدفق السحابة', () {
    test('محادثة جديدة من السحابة تُنشأ محليًا وتُستقبل رسائلها', () async {
      final newConv = ConversationIds.direct(me, 'dave');
      dir.byUid['dave'] = user('dave', 'pkDave');
      engine.start();
      remote.convController.add([RemoteConversation(id: newConv, kind: 'direct', memberIds: [me, 'dave'])]);
      await pumpEventQueue();
      await engine.idle;

      expect(await store.getConversation(newConv), isNotNull);
      expect(store.users['dave']!.publicKey, 'pkDave');

      remote.msgControllers[newConv]!.add([
        RemoteMessage(
          id: 'd2',
          conversationId: newConv,
          senderId: 'dave',
          type: 'text',
          ciphertext: 'pkDave->pkMe|ثانية',
          nonce: 'n',
          createdAt: DateTime(2026, 1, 1, 11, 2),
        ),
        RemoteMessage(
          id: 'd1',
          conversationId: newConv,
          senderId: 'dave',
          type: 'text',
          ciphertext: 'pkDave->pkMe|أولى',
          nonce: 'n',
          createdAt: DateTime(2026, 1, 1, 11, 1),
        ),
      ]);
      await pumpEventQueue();
      await engine.idle;

      expect(store.messages['d1']!.body, 'أولى');
      expect(store.messages['d2']!.body, 'ثانية');
      expect(remote.acks.first.ids, ['d1']); // عولجت بترتيب الوقت
    });

    test('المجموعات تُتجاهل في هذه المرحلة', () async {
      await engine.syncConversations([RemoteConversation(id: 'g1', kind: 'group', memberIds: [me, bob, carol])]);
      expect(await store.getConversation('g1'), isNull);
    });
  });

  group('ChatService', () {
    late ChatService chats;

    setUp(() {
      chats = ChatService(myUid: me, store: store, engine: engine, newId: () => 'id${++idCounter}', now: () => clock);
    });

    test('نص فارغ أو طويل جدًا لا يُحفظ', () async {
      expect(await chats.sendText(convBob, '   '), isNull);
      expect(await chats.sendText(convBob, 'x' * (ChatService.maxTextLength + 1)), isNull);
      expect(store.messages, isEmpty);
    });

    test('يحفظ pending محليًا أولًا ثم يرسل', () async {
      final m = await chats.sendText(convBob, '  مرحبا  ');
      expect(m!.body, 'مرحبا');
      expect(m.status, MessageStatus.pending);
      expect(store.messages['id1'], isNotNull);
      await pumpEventQueue();
      expect(store.messages['id1']!.status, MessageStatus.sent);
    });

    test('دون اتصال: تبقى محفوظة pending', () async {
      remote.sendError = Exception('offline');
      await chats.sendText(convBob, 'x');
      await pumpEventQueue();
      expect(store.messages['id1']!.status, MessageStatus.pending);
    });

    test('retry: failed ← pending ← sent', () async {
      remote.sendError = const PermanentSendFailure();
      await chats.sendText(convBob, 'x');
      await pumpEventQueue();
      expect(store.messages['id1']!.status, MessageStatus.failed);

      remote.sendError = null;
      await chats.retry('id1');
      await pumpEventQueue();
      expect(store.messages['id1']!.status, MessageStatus.sent);
    });

    test('openDirect: معرّف مرتّب وتخزين المستخدم', () async {
      final id = await chats.openDirect(user('aaa', 'pkA'));
      expect(id, 'aaa_me');
      expect(store.users['aaa'], isNotNull);
      expect((await store.getConversation(id))!.memberIds, [me, 'aaa']);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/conversation_ids.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/services/crypto/group_message_cipher.dart';
import 'package:mychat/services/sync/peer_resolver.dart';
import 'package:mychat/services/sync/sync_engine.dart';

import '../helpers/fakes.dart';

const me = 'me';
const bob = 'bob';
const carol = 'carol';
const g1 = 'g1';

AppUser user(String uid, String key) => AppUser(uid: uid, displayName: uid, phone: '+1$uid', publicKey: key);

GroupMessageCipher cipherOf(String key) => GroupMessageCipher(envelopes: FakeCipher(key), body: FakeFileCipher());

void main() {
  late FakeChatLocalStore store;
  late FakeRemote remote;
  late FakeUserDirectory dir;
  late SyncEngine engine;
  late DateTime clock;

  SyncEngine makeEngine({bool withGroupCipher = true}) => SyncEngine(
        myUid: me,
        store: store,
        remote: remote,
        peers: PeerResolver(store, dir),
        cipher: FakeCipher('pkMe'),
        groupCipher: withGroupCipher ? cipherOf('pkMe') : null,
        now: () => clock,
      );

  setUp(() async {
    store = FakeChatLocalStore();
    remote = FakeRemote();
    dir = FakeUserDirectory()
      ..byUid[bob] = user(bob, 'pkBob')
      ..byUid[carol] = user(carol, 'pkCarol');
    clock = DateTime(2026, 1, 1, 12);
    engine = makeEngine();
    await store.upsertConversation(
      id: g1,
      kind: ConversationKind.group,
      memberIds: [me, bob, carol],
      adminIds: [me],
      title: 'الأصدقاء',
    );
  });

  tearDown(() => engine.dispose());

  Message pending(String id, {String body = 'مرحبًا'}) => Message(
        id: id,
        conversationId: g1,
        senderId: me,
        type: MessageType.text,
        createdAt: DateTime(2026, 1, 1, 11),
        body: body,
      );

  /// رسالة جماعية واردة من [from] بمفتاح [fromKey] إلى الأعضاء المحدّدين.
  Future<RemoteMessage> incoming(
    String id, {
    String from = bob,
    String fromKey = 'pkBob',
    String body = 'أهلًا',
    Map<String, String> to = const {'me': 'pkMe', 'carol': 'pkCarol'},
    String conv = g1,
  }) async {
    final enc = await cipherOf(fromKey).encrypt(plaintext: body, memberPublicKeys: to);
    return RemoteMessage(
      id: id,
      conversationId: conv,
      senderId: from,
      type: 'text',
      ciphertext: enc.ciphertext,
      nonce: '',
      keyEnvelopes: enc.keyEnvelopes,
      createdAt: DateTime(2026, 1, 1, 11, 5),
    );
  }

  group('الإرسال', () {
    test('غلاف لكل عضو (غيري) ويُرسل بعلم isGroup ثم sent', () async {
      await store.insertMessageIfAbsent(pending('m1', body: 'سرّي'), incoming: false);
      await engine.flushOutbox();

      final r = remote.sent.single;
      expect(r.keyEnvelopes.keys.toSet(), {bob, carol});
      expect(r.nonce, '');
      expect(remote.groupSends, ['m1']);
      expect(store.messages['m1']!.status, MessageStatus.sent);

      // كل عضو يفكّها بغلافه
      final plain = await cipherOf('pkBob').decrypt(
        ciphertext: r.ciphertext,
        keyEnvelopes: r.keyEnvelopes,
        myUid: bob,
        senderPublicKey: 'pkMe',
      );
      expect(plain, 'سرّي');
    });

    test('عضو بلا مفتاح عام يُتخطّى والرسالة تُرسل للباقين', () async {
      dir.byUid[carol] = user(carol, '');
      await store.insertMessageIfAbsent(pending('m1'), incoming: false);
      await engine.flushOutbox();
      expect(remote.sent.single.keyEnvelopes.keys, [bob]);
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('لا عضو بمفتاح صالح: failed', () async {
      dir.byUid[bob] = user(bob, '');
      dir.byUid[carol] = user(carol, '');
      await store.insertMessageIfAbsent(pending('m1'), incoming: false);
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.failed);
      expect(remote.sent, isEmpty);
    });

    test('أعضاء غير معروفين محليًا ودون اتصال: تبقى pending', () async {
      dir.offline = true;
      await store.insertMessageIfAbsent(pending('m1'), incoming: false);
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.pending);
      expect(remote.sent, isEmpty);
    });

    test('فشل مؤقت من السحابة يبقيها pending ثم تنجح', () async {
      await store.insertMessageIfAbsent(pending('m1'), incoming: false);
      remote.sendError = Exception('timeout');
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.pending);
      remote.sendError = null;
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('بلا مشفّر جماعي: failed', () async {
      engine.dispose();
      engine = makeEngine(withGroupCipher: false);
      await store.insertMessageIfAbsent(pending('m1'), incoming: false);
      await engine.flushOutbox();
      expect(store.messages['m1']!.status, MessageStatus.failed);
    });
  });

  group('الاستقبال', () {
    test('تُفك بالغلاف الخاص بي وتُحفظ delivered مع إشعار استلام', () async {
      await engine.handleRemoteMessage(await incoming('r1', body: 'أهلًا بالجميع'));
      final m = store.messages['r1']!;
      expect(m.body, 'أهلًا بالجميع');
      expect(m.status, MessageStatus.delivered);
      expect(m.senderId, bob);
      expect(remote.acks.single.read, isFalse);
      expect((await store.getConversation(g1))!.unreadCount, 1);
    });

    test('لا غلاف لي (انضممت بعدها): تُحفظ بنص null', () async {
      await engine.handleRemoteMessage(await incoming('r1', to: {'carol': 'pkCarol'}));
      expect(store.messages['r1']!.body, isNull);
    });

    test('مفتاح مرسل خاطئ: بنص null', () async {
      await engine.handleRemoteMessage(await incoming('r1', fromKey: 'pkEvil'));
      expect(store.messages['r1']!.body, isNull);
    });

    test('تغيّر مفتاح المرسل: يُحدَّث من الدليل ثم تُفك', () async {
      await store.upsertUser(user(bob, 'oldKey'));
      await engine.handleRemoteMessage(await incoming('r1', body: 'جديد'));
      expect(store.messages['r1']!.body, 'جديد');
    });

    test('فشل شبكة أثناء جلب مفتاح المرسل: لا تُحفظ', () async {
      dir.offline = true;
      await engine.handleRemoteMessage(await incoming('r1'));
      expect(store.messages, isEmpty);
    });

    test('محادثة جماعية غير متزامنة بعد: تُتجاهل دون إنشاء محادثة فردية', () async {
      await engine.handleRemoteMessage(await incoming('r1', conv: 'unknownGroup'));
      expect(store.messages, isEmpty);
      expect(await store.getConversation('unknownGroup'), isNull);
    });

    test('تكرار الرسالة لا يُحفظ مرتين', () async {
      final r = await incoming('r1');
      await engine.handleRemoteMessage(r);
      await engine.handleRemoteMessage(r);
      expect(store.messages.length, 1);
      expect(remote.acks.length, 1);
    });
  });

  group('إشعارات رسائلي في مجموعة', () {
    RemoteMessage mine({Set<String> delivered = const {}, Set<String> read = const {}}) => RemoteMessage(
          id: 'm1',
          conversationId: g1,
          senderId: me,
          type: 'text',
          ciphertext: 'x',
          nonce: '',
          createdAt: DateTime(2026),
          deliveredTo: delivered,
          readBy: read,
        );

    setUp(() => store.insertMessageIfAbsent(pending('m1'), incoming: false));

    Future<MessageStatus> statusAfter(RemoteMessage r) async {
      await engine.handleRemoteMessage(r);
      return store.messages['m1']!.status;
    }

    test('ظهورها في السحابة: sent', () async {
      expect(await statusAfter(mine()), MessageStatus.sent);
    });

    test('استلام عضو واحد من اثنين: ما زالت sent', () async {
      expect(await statusAfter(mine(delivered: {bob})), MessageStatus.sent);
    });

    test('استلام الجميع: delivered', () async {
      expect(await statusAfter(mine(delivered: {bob, carol})), MessageStatus.delivered);
    });

    test('قراءة عضو واحد فقط: delivered لا read', () async {
      expect(await statusAfter(mine(delivered: {bob, carol}, read: {bob})), MessageStatus.delivered);
    });

    test('قراءة الجميع: read', () async {
      expect(await statusAfter(mine(delivered: {bob, carol}, read: {bob, carol})), MessageStatus.read);
    });

    test('القراءة تكفي عن الاستلام للعضو نفسه', () async {
      expect(await statusAfter(mine(read: {bob, carol})), MessageStatus.read);
    });
  });

  group('مزامنة بيانات المجموعة', () {
    test('مجموعة جديدة من السحابة تُنشأ محليًا بعنوانها ومشرفيها', () async {
      await engine.syncConversations([
        const RemoteConversation(id: 'g2', kind: 'group', memberIds: [me, bob], adminIds: [bob], title: 'العمل'),
      ]);
      final c = (await store.getConversation('g2'))!;
      expect(c.kind, ConversationKind.group);
      expect(c.title, 'العمل');
      expect(c.adminIds, [bob]);
      expect(remote.msgControllers.containsKey('g2'), isTrue); // بدأ الاستماع لرسائلها
    });

    test('تغيير العنوان والأعضاء والمشرفين من الآخرين يُطبَّق محليًا', () async {
      await engine.syncConversations([
        const RemoteConversation(id: g1, kind: 'group', memberIds: [me, bob], adminIds: [me, bob], title: 'اسم جديد'),
      ]);
      final c = (await store.getConversation(g1))!;
      expect(c.title, 'اسم جديد');
      expect(c.memberIds, [me, bob]);
      expect(c.adminIds, [me, bob]);
    });

    test('أعضاء المجموعة تُجلب ملفاتهم (مفاتيحهم) مسبقًا', () async {
      await engine.syncConversations([
        const RemoteConversation(id: g1, kind: 'group', memberIds: [me, bob, carol], adminIds: [me], title: 'ت'),
      ]);
      expect(store.users[bob]!.publicKey, 'pkBob');
      expect(store.users[carol]!.publicKey, 'pkCarol');
    });

    test('مجموعة لست عضوًا فيها تُتجاهل', () async {
      await engine.syncConversations([
        const RemoteConversation(id: 'gx', kind: 'group', memberIds: [bob, carol], adminIds: [bob], title: 'غريبة'),
      ]);
      expect(await store.getConversation('gx'), isNull);
    });

    test('الإزالة من المجموعة توقف استقبال رسائلها وتُبقي السجل', () async {
      engine.start();
      remote.convController.add([
        const RemoteConversation(id: g1, kind: 'group', memberIds: [me, bob, carol], adminIds: [me], title: 'ت'),
      ]);
      await pumpEventQueue();
      await engine.idle;

      remote.msgControllers[g1]!.add([await incoming('r1', body: 'قبل الإزالة')]);
      await pumpEventQueue();
      await engine.idle;
      expect(store.messages.containsKey('r1'), isTrue);

      remote.convController.add(const []); // اختفت من استعلام عضويتي
      await pumpEventQueue();
      await engine.idle;

      remote.msgControllers[g1]!.add([await incoming('r2', body: 'بعد الإزالة')]);
      await pumpEventQueue();
      await engine.idle;
      expect(store.messages.containsKey('r2'), isFalse);
      expect(store.messages.containsKey('r1'), isTrue); // السجل باقٍ
      expect(await store.getConversation(g1), isNotNull);
    });

    test('المحادثة الفردية والمجموعة معًا من نفس اللقطة', () async {
      final direct = ConversationIds.direct(me, bob);
      await engine.syncConversations([
        RemoteConversation(id: direct, kind: 'direct', memberIds: [me, bob]),
        const RemoteConversation(id: g1, kind: 'group', memberIds: [me, bob, carol], adminIds: [me], title: 'ت'),
      ]);
      expect((await store.getConversation(direct))!.kind, ConversationKind.direct);
      expect((await store.getConversation(g1))!.kind, ConversationKind.group);
    });
  });
}

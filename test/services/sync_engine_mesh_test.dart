import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/conversation_ids.dart';
import 'package:mychat/domain/entities/attachment.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/domain/entities/message.dart';
import 'package:mychat/domain/entities/message_status.dart';
import 'package:mychat/domain/entities/user.dart';
import 'package:mychat/domain/repositories/remote_chat_gateway.dart';
import 'package:mychat/services/mesh/mesh_envelope.dart';
import 'package:mychat/services/sync/peer_resolver.dart';
import 'package:mychat/services/sync/sync_engine.dart';

import '../helpers/fakes.dart';

const me = 'me';
const bob = 'bob';
const dave = 'dave';
final convBob = ConversationIds.direct(me, bob);

AppUser user(String uid, String key) => AppUser(uid: uid, displayName: uid, phone: '+1$uid', publicKey: key);

void main() {
  late FakeChatLocalStore store;
  late FakeRemote remote;
  late FakeUserDirectory dir;
  late SyncEngine engine;
  late DateTime clock;
  late List<MeshEnvelope> meshed;
  late bool online;
  late bool meshFails;

  setUp(() async {
    store = FakeChatLocalStore();
    remote = FakeRemote();
    dir = FakeUserDirectory()
      ..byUid[bob] = user(bob, 'pkBob')
      ..byUid[dave] = user(dave, 'pkDave');
    clock = DateTime(2026, 1, 1, 12);
    meshed = [];
    online = false;
    meshFails = false;
    engine = SyncEngine(
      myUid: me,
      store: store,
      remote: remote,
      peers: PeerResolver(store, dir),
      cipher: FakeCipher('pkMe'),
      meshSend: (e) async {
        if (meshFails) throw StateError('no mesh');
        meshed.add(e);
        return true;
      },
      isOnline: () => online,
      now: () => clock,
    );
    await store.upsertConversation(id: convBob, kind: ConversationKind.direct, memberIds: [me, bob]);
  });

  tearDown(() => engine.dispose());

  Message pending(String id, int minute, {String body = 'hi', MessageType type = MessageType.text}) => Message(
        id: id,
        conversationId: convBob,
        senderId: me,
        type: type,
        createdAt: DateTime(2026, 1, 1, 11, minute),
        body: body,
      );

  MeshEnvelope inbound(String id, {String from = bob, String to = me, String key = 'pkBob', String body = 'مرحبا', int hop = 0}) =>
      MeshEnvelope(
        type: MeshEnvelopeType.msg,
        id: id,
        from: from,
        to: to,
        ts: DateTime(2026, 1, 1, 11, 5).millisecondsSinceEpoch,
        ttl: 5,
        hop: hop,
        nonce: 'n',
        ciphertext: '$key->pkMe|$body',
        sig: 's',
      );

  group('الصادر عبر الـMesh', () {
    test('دون إنترنت: تذهب للـMesh فورًا بلا محاولة سحابة وتبقى pending', () async {
      await store.insertMessageIfAbsent(pending('m1', 1, body: 'سلام'), incoming: false);
      await engine.flushOutbox();

      expect(remote.sent, isEmpty);
      final e = meshed.single;
      expect(e.id, 'm1');
      expect(e.from, me);
      expect(e.to, bob);
      expect(e.ciphertext, 'pkMe->pkBob|سلام');
      expect(e.nonce, 'n');
      expect(e.ts, DateTime(2026, 1, 1, 11, 1).millisecondsSinceEpoch);
      expect(store.messages['m1']!.status, MessageStatus.pending);
    });

    test('جولات التفريغ اللاحقة لا تعيد إدخالها في الـMesh', () async {
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await engine.flushOutbox();
      await engine.flushOutbox();
      expect(meshed.length, 1);
    });

    test('عدة رسائل بلا إنترنت: كلها تخرج للـMesh ولا تتوقف المحادثة', () async {
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await store.insertMessageIfAbsent(pending('m2', 2), incoming: false);
      await store.insertMessageIfAbsent(pending('m3', 3), incoming: false);
      await engine.flushOutbox();
      expect(meshed.map((e) => e.id), ['m1', 'm2', 'm3']);
    });

    test('بعد عودة الإنترنت تصل السحابة وتصبح sent (والمعرّف واحد)', () async {
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await engine.flushOutbox();
      online = true;
      await engine.flushOutbox();

      expect(remote.sent.single.id, 'm1');
      expect(store.messages['m1']!.status, MessageStatus.sent);
      expect(meshed.length, 1);
    });

    test('متصل ونجحت السحابة: لا تمرّ بالـMesh', () async {
      online = true;
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await engine.flushOutbox();
      expect(meshed, isEmpty);
      expect(store.messages['m1']!.status, MessageStatus.sent);
    });

    test('متصل وفشل مؤقت في السحابة: تمرّ بالـMesh وتبقى pending مع retryCount', () async {
      online = true;
      remote.sendError = Exception('timeout');
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await engine.flushOutbox();

      expect(meshed.single.id, 'm1');
      expect(store.messages['m1']!.status, MessageStatus.pending);
      expect(store.messages['m1']!.retryCount, 1);
    });

    test('فشل دائم في السحابة: failed ولا Mesh', () async {
      online = true;
      remote.sendError = const PermanentSendFailure('denied');
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await engine.flushOutbox();
      expect(meshed, isEmpty);
      expect(store.messages['m1']!.status, MessageStatus.failed);
    });

    test('فشل الـMesh دون إنترنت: تبقى pending وتوقف المحادثة', () async {
      meshFails = true;
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await store.insertMessageIfAbsent(pending('m2', 2), incoming: false);
      await engine.flushOutbox();
      expect(meshed, isEmpty);
      expect(store.messages['m1']!.status, MessageStatus.pending);
      expect(remote.sent, isEmpty);
    });

    test('نص طويل جدًا لا يمرّ بالـMesh', () async {
      await store.insertMessageIfAbsent(pending('m1', 1, body: 'x' * 20000), incoming: false);
      await engine.flushOutbox();
      expect(meshed, isEmpty);
      expect(store.messages['m1']!.status, MessageStatus.pending);
    });

    test('الوسائط (غير النص) لا تمرّ بالـMesh', () async {
      await store.insertMessageIfAbsent(
        Message(
          id: 'p1',
          conversationId: convBob,
          senderId: me,
          type: MessageType.image,
          createdAt: DateTime(2026, 1, 1, 11, 1),
          attachments: const [Attachment(id: 'a1', messageId: 'p1', type: MessageType.image, localPath: '/x.jpg')],
        ),
        incoming: false,
      );
      await engine.flushOutbox();
      expect(meshed, isEmpty);
    });

    test('بلا meshSend: السلوك القديم (محاولة سحابة حتى دون إنترنت)', () async {
      final plain = SyncEngine(
        myUid: me,
        store: store,
        remote: remote,
        peers: PeerResolver(store, dir),
        cipher: FakeCipher('pkMe'),
        isOnline: () => false,
        now: () => clock,
      );
      addTearDown(plain.dispose);
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await plain.flushOutbox();
      expect(remote.sent.single.id, 'm1');
    });
  });

  group('الوارد عبر الـMesh', () {
    test('يُحفظ delivered بنقل mesh وعدد القفزات ويعيد true', () async {
      expect(await engine.handleMeshMessage(inbound('x1', hop: 2)), isTrue);
      final m = store.messages['x1']!;
      expect(m.body, 'مرحبا');
      expect(m.senderId, bob);
      expect(m.conversationId, convBob);
      expect(m.status, MessageStatus.delivered);
      expect(m.transport, Transport.mesh);
      expect(m.hopCount, 2);
      expect(m.createdAt, DateTime(2026, 1, 1, 11, 5));
    });

    test('محادثة غير موجودة تُنشأ', () async {
      expect(await engine.handleMeshMessage(inbound('x1', from: dave, key: 'pkDave')), isTrue);
      final conv = await store.getConversation(ConversationIds.direct(me, dave));
      expect(conv, isNotNull);
      expect(store.messages['x1']!.conversationId, ConversationIds.direct(me, dave));
    });

    test('وصول نفس الرسالة لاحقًا من السحابة لا يكرّرها', () async {
      await engine.handleMeshMessage(inbound('x1'));
      await engine.handleRemoteMessage(RemoteMessage(
        id: 'x1',
        conversationId: convBob,
        senderId: bob,
        type: 'text',
        ciphertext: 'pkBob->pkMe|مرحبا',
        nonce: 'n',
        createdAt: DateTime(2026, 1, 1, 11, 5),
      ));
      expect(store.messages.values.where((m) => m.id == 'x1').length, 1);
    });

    test('رسالة موجودة أصلًا: true دون إدراج ثانٍ', () async {
      await engine.handleMeshMessage(inbound('x1'));
      expect(await engine.handleMeshMessage(inbound('x1')), isTrue);
      expect(store.messages.length, 1);
    });

    test('تعذّر فك التشفير (مفتاح خاطئ): false ولا حفظ', () async {
      expect(await engine.handleMeshMessage(inbound('x1', key: 'pkEvil')), isFalse);
      expect(store.messages, isEmpty);
    });

    test('مرسل مجهول بلا إنترنت: false', () async {
      dir.offline = true;
      expect(await engine.handleMeshMessage(inbound('x1', from: 'stranger')), isFalse);
      expect(store.messages, isEmpty);
    });

    test('مرسل مجهول ومعروف في الدليل: يُجلب مفتاحه ويُقبل', () async {
      expect(await engine.handleMeshMessage(inbound('x1', from: dave, key: 'pkDave')), isTrue);
    });

    test('ظرف ليس لي، أو ACK، أو منّي: false', () async {
      expect(await engine.handleMeshMessage(inbound('x1', to: 'someone')), isFalse);
      expect(await engine.handleMeshMessage(inbound('x2', from: me)), isFalse);
      final ack = MeshEnvelope.ack(messageId: 'x3', from: bob, to: me, at: clock);
      expect(await engine.handleMeshMessage(ack), isFalse);
      expect(store.messages, isEmpty);
    });

    test('المحادثة المفتوحة: تُعلَّم مقروءة فورًا', () async {
      engine.setActiveConversation(convBob);
      await engine.handleMeshMessage(inbound('x1'));
      expect(store.messages['x1']!.status, MessageStatus.read);
    });
  });

  group('ACK الـMesh', () {
    test('تجعل رسالتي pending ← delivered', () async {
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      engine.onMeshAck('m1');
      await engine.idle;
      expect(store.messages['m1']!.status, MessageStatus.delivered);
      expect(store.messages['m1']!.deliveredAt, clock);
    });

    test('لا تُنزل حالة read إلى delivered', () async {
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await store.transition('m1', MessageStatus.read);
      engine.onMeshAck('m1');
      await engine.idle;
      expect(store.messages['m1']!.status, MessageStatus.read);
    });

    test('ACK لمعرّف مجهول لا يرمي', () async {
      engine.onMeshAck('nope');
      await engine.idle;
    });

    test('بعد ACK تخرج الرسالة من الصندوق فلا تُرسل للسحابة', () async {
      await store.insertMessageIfAbsent(pending('m1', 1), incoming: false);
      await engine.flushOutbox();
      engine.onMeshAck('m1');
      await engine.idle;
      online = true;
      await engine.flushOutbox();
      expect(remote.sent, isEmpty);
    });
  });
}
